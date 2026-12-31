import AVFoundation

// Run the built-in piano track through the streaming resource loader.
@main @MainActor struct SpaceSessionCheck {
  static func main() async throws {
    let root=URL.temporaryDirectory.appending(path:UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:root)}
    let wav=root.appending(path:"preview.wav"),mp4=root.appending(path:"preview.m4a")
    try PreviewSong.audio().write(to:wav)
    let file=try AVAudioFile(forReading:wav)
    let format=file.processingFormat
    let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:AVAudioFrameCount(file.length))!
    try file.read(into:buffer)
    let encoded=try AVAudioFile(forWriting:mp4,settings:[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:format.sampleRate,AVNumberOfChannelsKey:2,AVEncoderBitRateKey:96000])
    try encoded.write(from:buffer)
    encoded.close()
    let bytes=try Data(contentsOf:mp4)
    let domains=(0..<3).map{_ in UUID().uuidString}
    defer { for d in domains { UserDefaults.standard.removePersistentDomain(forName:d) } }
    func client(_ n:Int)->Player {
      let store=UserDefaults(suiteName:domains[n])!
      let p=Player(likes:Likes(store,directory:root.appending(path:domains[n])),resolve:{_ in
        let url=URL(string:"https://example.invalid/preview?expire=4102444800")!
        let source=AudioSource(url:url,length:bytes.count,duration:40,readRange:{range in bytes.subdata(in:range)})
        return .init(files:[source],playlist:nil)
      },artwork:{_ in nil})
      p.select("YouTube Music");p.online=false;p.autoplay=false;p.control(.volume(0));p.startClock()
      return p
    }
    let a=client(0),b=client(1),c=client(2)
    let all=[a,b,c]
    defer {for p in all {p.detach()}}
    func check(_ title:String,_ condition:()->Bool)async throws {
      for _ in 0..<140 {
        if condition(){print("PASS",title);return}
        try await Task.sleep(for:.milliseconds(100))
      }
      print("FAIL",title,all.map{[$0.soundspace.message,$0.uri ?? "-",String($0.time),String($0.playing),$0.error]})
      throw URLError(.timedOut)
    }
    let first=LikedTrack(song:PreviewSong.info,source:"YouTube Music",uri:"TestTrack01",file:nil)
    let second=LikedTrack(song:PreviewSong.info,source:"YouTube Music",uri:"TestTrack02",file:nil)
    a.soundspace.start(a,name:"Host",create:true)
    try await check("host"){a.soundspace.live}
    b.soundspace.invitation=a.soundspace.code
    c.soundspace.invitation=SpaceInvite.prefix+a.soundspace.code
    for p in [b,c]{p.soundspace.start(p,name:"Guest",create:false)}
    try await check("code and link"){all.allSatisfy{$0.soundspace.names.count==3}}
    b.playStream(first)
    try await check("guest play"){all.allSatisfy{$0.playing && $0.uri==first.uri}}
    c.enqueue(second)
    try await check("shared queue"){all.allSatisfy{$0.soundspace.lineup.first?.video==second.uri}}
    c.seek(14)
    try await check("guest seek"){all.allSatisfy{$0.playbackPosition>13 && abs($0.playbackPosition-a.playbackPosition)<0.7}}
    print("positions",all.map{$0.playbackPosition})
    b.control(.toggle)
    try await check("pause"){all.allSatisfy{!$0.playing}}
    c.control(.toggle)
    try await check("resume"){all.allSatisfy{$0.playing}}
    b.control(.next)
    try await check("queue advance"){all.allSatisfy{$0.playing && $0.uri==second.uri}}
    b.soundspace.leave()
    try await check("leave"){a.soundspace.names.count==2}
    a.soundspace.leave()
    try await check("end"){!c.soundspace.active}
  }
}
