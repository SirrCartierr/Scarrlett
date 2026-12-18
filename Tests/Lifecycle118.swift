import AVFoundation

// The fixture is original PCM. Real AVQueuePlayer and resource callbacks,
// with a controllable wall clock and injected lookup/transport failures.
private actor Server {
  var calls=[String:Int]()
  var instant=Date()
  var reject=false
  let bytes:Data
  init(_ bytes:Data) { self.bytes=bytes }
  func advance(_ minutes:Int) {instant.addTimeInterval(Double(minutes)*60)}
  func count(_ id:String)->Int {calls[id] ?? 0}
  func resolve(_ id:String) async throws ->TrackStreams {
    let n=(calls[id] ?? 0)+1
    calls[id]=n
    if id=="IdleTrack01" && n==1 {try await Task.sleep(for:.seconds(3))}
    if id=="IdleTrack03" && n==1 {throw StreamIssue.unavailable("Injected preload failure")}
    let expiry=Int(instant.timeIntervalSince1970)+1200
    let url=URL(string:"https://example.invalid/media?expire=\(expiry)")!
    let data=bytes
    let source=AudioSource(url:url,length:data.count,duration:8,readRange:{r in
      if id=="IdleTrack04" && n==1 {throw StreamIssue.media(410)}
      if id=="IdleTrack05" && n==1 {throw StreamIssue.decoder}
      try await Task.sleep(for:.milliseconds(12))
      return data.subdata(in:r)
    })
    return .init(files:[source],playlist:nil)
  }
}
@main @MainActor struct Lifecycle {
  static func now()->Double {ProcessInfo.processInfo.systemUptime}
  static func wait(_ limit:Double=6,_ f:()->Bool) async throws {
    let t=now()
    while !f() && now()-t<limit {try await Task.sleep(for:.milliseconds(10))}
  }
  static func main() async throws {
    let url=URL.temporaryDirectory.appending(path:UUID().uuidString+".m4a")
    defer {try? FileManager.default.removeItem(at:url)}
    let file=try AVAudioFile(forWriting:url,settings:[AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:48000,AVNumberOfChannelsKey:2,AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false,AVLinearPCMIsNonInterleaved:false])
    let buf=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:384000)!
    buf.frameLength=384000
    for i in 0..<384000 {
      let v=Float(0.01*sin(Double(i)*2*Double.pi/120))
      for c in 0...1 {buf.floatChannelData![c][i]=v}
    }
    try file.write(from:buf);file.close()
    let server=try Server(Data(contentsOf:url))
    let p=Player(resolve:{try await server.resolve($0)},artwork:{_ in nil})
    p.select("YouTube Music");p.online=false;p.localForTest();p.autoplay=false;p.control(.volume(0));p.startClock()
    let songs=(0...20).map{n in LikedTrack(song:.init(title:"Test \(n)",artist:"Test",album:"Idle",duration:8),source:"YouTube Music",uri:String(format:"IdleTrack%02d",n),file:nil)}
    var failed=0
    func check(_ condition:Bool,_ msg:String) {
      if !condition {failed+=1}
      print(condition ? "PASS":"FAIL",msg,p.uri ?? "-",p.time,p.error)
    }
    var staged=false,preloadFailed=false
    p.trace={ _,e in
      if e=="staged" {staged=true}
      if e=="prepare retry" {preloadFailed=true}
      if e.hasPrefix("refresh") || e=="recovery" || e=="discard stale preparation" {print(e)}
    }
    let base=Date()
    var clock=base
    #if UPDATED
    p.streamDate={clock}
    #endif
    for (i,minutes) in [5,15,30,60].enumerated() {
      let next=i==0 ? 1:6+i
      staged=false
      p.startCollection([songs[0],songs[next]],at:songs[0])
      try await wait {p.playing && (i==0 ? p.preparingID != nil:staged)}
      check(p.playing && p.preparingID==songs[next].uri,"prepared before idle")
      if p.playing {p.control(.toggle)}
      clock=clock.addingTimeInterval(Double(minutes)*60)
      await server.advance(minutes)
      let t=now()
      p.control(.next)
      try await wait {p.playing}
      let elapsed=now()-t
      let calls=await server.count(songs[next].uri!)
      print("IDLE",minutes,"delay",elapsed,"resolutions",calls)
      check(p.playing && p.uri==songs[next].uri,"selected after \(minutes)m")
      #if UPDATED
      check(elapsed<2 && calls>=2,"discarded stale work")
      #endif
    }
    p.startCollection([songs[2],songs[3]],at:songs[2])
    try await wait {preloadFailed}
    p.control(.next)
    try await wait {p.playing}
    check(preloadFailed && p.playing && p.uri==songs[3].uri,"failed preload retried directly")
    for i in [4,5] {
      p.playStream(songs[i]);try await wait {p.playing}
      check(p.playing && p.uri==songs[i].uri,"recovered source \(i)")
    }
    for i in 0...20 {p.playStream(songs[i])}
    try await wait {p.playing}
    check(p.playing && p.uri==songs[20].uri,"rapid changes")
    #if UPDATED
    p.seek(3)
    try await wait {p.time>3.1}
    p.powerChanged(waking:false)
    p.powerChanged(waking:true)
    try await wait {p.playing && p.time>3.3}
    check(p.playing && p.time>3.3,"wake and position")
    p.control(.toggle)
    let at=p.time
    p.powerChanged(waking:false);p.powerChanged(waking:true)
    try await Task.sleep(for:.milliseconds(200))
    check(!p.playing && p.time==at,"paused wake")
    p.control(.toggle)
    try await wait {p.playing && p.time>at}
    check(p.playing && p.time>at,"resume after wake")
    p.networkChanged(available:false)
    p.playStream(songs[11])
    try await Task.sleep(for:.milliseconds(200))
    check(!p.playing && p.status.contains("network"),"disconnected")
    p.networkChanged(available:true)
    try await wait {p.playing}
    check(p.playing && p.uri==songs[11].uri,"reconnect")
    p.control(.toggle)
    p.seek(1.75)
    clock=clock.addingTimeInterval(3600)
    await server.advance(60)
    p.control(.toggle)
    try await wait {p.playing && p.time>1.75}
    check(p.playing && (1.75...2.5).contains(p.time),"fresh paused source retained position")
    #endif
    p.stop()
    print("FAILURES",failed)
  }
}
extension Player {
  func localForTest() {
    #if UPDATED
    localLyrics=false
    #endif
  }
}
