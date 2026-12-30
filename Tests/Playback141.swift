import AVFoundation

// Exercise the streaming resource loader offline with three copies of the built-in preview.
@main @MainActor struct Playback141 {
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
    let domain=UUID().uuidString
    let defaults=UserDefaults(suiteName:domain)!
    defer {defaults.removePersistentDomain(forName:domain)}
    let p=Player(likes:Likes(defaults),resolve:{ id in
      let url=URL(string:"https://example.invalid/"+id+"?expire=4102444800")!
      let source=AudioSource(url:url,length:bytes.count,duration:40,readRange:{ bytes.subdata(in:$0) })
      return .init(files:[source],playlist:nil)
    },artwork:{_ in nil})
    p.select("YouTube Music")
    p.online=false
    p.autoplay=false
    p.control(.volume(0))
    p.startClock()
    let songs=(1...3).map { LikedTrack(song:PreviewSong.info,source:"YouTube Music",uri:"TestTrack0\($0)",file:nil) }
    var boundaries=0
    p.trace={_,event in if event=="boundary" {boundaries+=1} }
    p.startCollection(songs,at:songs[0])
    var sought=false, last="", tails=Set<String>(), checks=0
    let deadline=Date().addingTimeInterval(145)
    while Date()<deadline && boundaries<3 {
      try await Task.sleep(for:.milliseconds(50))
      guard p.playing,let id=p.uri else{continue}
      if last != id {
        print("Track",id)
        last=id
        p.sheet=LyricSheet(lines:[Line(time:0,words:"Start"),Line(time:10,words:"Middle"),Line(time:30,words:"Tail")])
      }
      if !sought && p.time>5 {
        p.control(.toggle)
        let here=p.displayTime
        try await Task.sleep(for:.milliseconds(300))
        precondition(!p.playing && abs(p.displayTime-here)<0.1)
        p.seek(2)
        p.control(.toggle)
        sought=true
        continue
      }
      if p.time>30.2 && p.time<39,let processor=p.processor,processor.output.load(ordering:.relaxed)>0.000001 {
        tails.insert(id)
      }
      if p.time>1 && abs(p.time-10)>0.2 && abs(p.time-30)>0.2 {
        precondition(p.active == (p.time>30 ? 2:p.time>10 ? 1:0))
        checks+=1
      }
    }
    print("Boundaries",boundaries,"tails",tails.count,"line checks",checks)
    precondition(sought && boundaries==3 && tails.count==3 && checks>100)
    p.stop()
    print("PASS three AAC streams with pause, backward seek, lyric timing and signal after 30 seconds")
  }
}
