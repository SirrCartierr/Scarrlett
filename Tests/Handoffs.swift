import AVFoundation

actor DropOnce {
  var failed=false
  func request(_ bytes:Data,_ r:Range<Int>) throws ->Data {
    if !failed { failed=true; return Data() }
    return bytes.subdata(in:r)
  }
}

@main @MainActor struct Handoffs {
  static func now()->Double { ProcessInfo.processInfo.systemUptime }
  static func fixture(_ url:URL) throws ->Data {
    let file=try AVAudioFile(forWriting:url,settings:[AVFormatIDKey:kAudioFormatLinearPCM,AVSampleRateKey:48000,AVNumberOfChannelsKey:2,AVLinearPCMBitDepthKey:16,AVLinearPCMIsFloatKey:false,AVLinearPCMIsBigEndianKey:false,AVLinearPCMIsNonInterleaved:false])
    let buf=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:96000)!
    buf.frameLength=buf.frameCapacity
    for i in 0..<96000 {
      let value=Float(0.025*sin(Double(i)*2*Double.pi/120))
      for c in 0...1 { buf.floatChannelData![c][i]=value }
    }
    try file.write(from:buf)
    file.close()
    return try Data(contentsOf:url)
  }
  static func main() async throws {
    let url=URL.temporaryDirectory.appending(path:UUID().uuidString+".m4a")
    defer { try? FileManager.default.removeItem(at:url) }
    let bytes=try fixture(url)
    let drop=DropOnce()
    let source=AudioSource(url:url,length:bytes.count,duration:2,readRange:{ try await drop.request(bytes,$0) })
    let p=Player(resolve:{ _ in TrackStreams(files:[source],playlist:nil) },artwork:{_ in nil})
    p.select("YouTube Music");p.online=false;p.autoplay=false;p.control(.volume(0));p.startClock()
    #if TONE
    // The test signal itself peaks below -32 dBFS. System gain is untouched.
    p.control(.volume(50))
    #endif
    #if ENDURANCE
    let count=90
    #else
    let count=11
    #endif
    let songs=(0..<count).map{ i in LikedTrack(song:.init(title:"Continuity \(i)",artist:"Test",album:"Boundary",duration:2),source:"YouTube Music",uri:String(format:"Fixture%04d",i),file:nil) }
    let origin=now()
    var starts=[Double](),ends=[Double](),order=[String](),retries=0
    p.trace={ t,event in
      print(String(format:"%.4f",t-origin),event)
      if event=="advancing" {
        starts.append(t);order.append(p.uri!)
        #if ENDURANCE
        if starts.count==1 || starts.count%10==0 {
          var info=mach_task_basic_info()
          var size=mach_msg_type_number_t(MemoryLayout.size(ofValue:info)/MemoryLayout<integer_t>.size)
          let rc=withUnsafeMutablePointer(to:&info) { address in
            address.withMemoryRebound(to:integer_t.self,capacity:Int(size)) {
              task_info(mach_task_self_,task_flavor_t(MACH_TASK_BASIC_INFO),$0,&size)
            }
          }
          if rc==KERN_SUCCESS { print("RSS",starts.count,info.resident_size) }
        }
        #endif
      }
      if event=="boundary" { ends.append(t) }
      if event=="range retry" { retries+=1 }
    }
    p.startCollection(songs,at:songs[0])
    while ends.count < songs.count && now()-origin<Double(count)*2+20 && p.error.isEmpty { try await Task.sleep(for:.milliseconds(4)) }
    print("order",order,"retry",retries,"end",ends.count,p.error)
    print("delays",zip(starts.dropFirst(),ends).map{($0-$1)*1000})
    p.stop()
    guard order==songs.compactMap(\.uri),retries==1,ends.count==count else { exit(1) }
    // Compare a separate, paused, fully primed player with the same custom loader.
    var delays=[Double]()
    for _ in 0..<5 {
      let loader=AudioRanges(source)
      try await loader.confirmOpening()
      let item=loader.item(),standby=AVPlayer()
      standby.volume=0;standby.replaceCurrentItem(with:item)
      let limit=now()+5
      while (standby.status != .readyToPlay || item.status != .readyToPlay) && now()<limit { try await Task.sleep(for:.milliseconds(5)) }
      guard standby.status == .readyToPlay,item.status == .readyToPlay,standby.rate==0,await standby.preroll(atRate:1) else {exit(2)}
      let start=now()
      standby.play()
      while standby.currentTime().seconds<=0 && now()-start<2 { try await Task.sleep(for:.milliseconds(1)) }
      guard standby.currentTime().seconds>0 else {exit(3)}
      delays.append((now()-start)*1000)
      standby.pause();standby.replaceCurrentItem(with:nil);loader.cancel()
    }
    print("standby",delays)
  }
}
