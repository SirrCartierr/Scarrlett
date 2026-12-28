import AVFoundation

// Run the built-in piano track through the streaming resource loader.
@main @MainActor struct StreamLyrics {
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
    defer { defaults.removePersistentDomain(forName:domain) }
    let p=Player(likes:Likes(defaults),resolve:{_ in
      let url=URL(string:"https://example.invalid/preview?expire=4102444800")!
      let source=AudioSource(url:url,length:bytes.count,duration:40,readRange:{range in
        try await Task.sleep(for:.milliseconds(15))
        return bytes.subdata(in:range)
      })
      return .init(files:[source],playlist:nil)
    },artwork:{_ in nil})
    p.select("YouTube Music")
    p.online=false
    p.autoplay=false
    p.control(.volume(0))
    p.startClock()
    let track=LikedTrack(song:PreviewSong.info,source:"YouTube Music",uri:"TestTrack01",file:nil)
    p.startCollection([track],at:track)
    for _ in 0..<600 where !p.playing {try await Task.sleep(for:.milliseconds(15))}
    guard p.playing else {print(p.error,p.status);exit(1)}
    defaults.set(4,forKey:"streamBoost")
    p.applyEffects()
    p.sheet=LyricSheet(lines:PreviewSong.lines,credit:"Preview")
    var seen=Set<Int>(),worst=0.0
    let cues=PreviewSong.lines.flatMap(\.cues)
    for _ in 0..<1250 {
      try await Task.sleep(for:.milliseconds(10))
      let t=p.displayTime
      if let i=cues.lastIndex(where:{$0.start<=t}),seen.insert(i).inserted,i>0 {
        worst=max(worst,t-cues[i].start)
      }
      if t>9.4 {break}
    }
    guard let fx=p.processor else {fatalError("No stream processor")}
    let input=fx.input.load(ordering:.relaxed),output=fx.output.load(ordering:.relaxed)
    print("PCM frames",fx.frames.load(ordering:.relaxed),"input",input,"output",output,"peak",fx.peak.load(ordering:.relaxed))
    precondition(input>0 && output>input*1.3 && fx.peak.load(ordering:.relaxed)<=0.981)
    print("Stream cues",seen.count,"max sampled onset lag",worst)
    precondition(seen.count>=12 && worst<0.1)
    p.control(.toggle)
    let paused=p.displayTime
    try await Task.sleep(for:.milliseconds(250))
    precondition(p.displayTime==paused)
    for i in [7,2] {
      p.seekLyric(PreviewSong.lines[i])
      try await Task.sleep(for:.milliseconds(300))
      precondition(p.active==i && p.displayTime==Double(i*4))
    }
    p.control(.toggle)
    try await Task.sleep(for:.milliseconds(900))
    print("Resumed",p.displayTime,p.active ?? -1)
    precondition(p.active==2 && p.displayTime>8)
    p.stop()
    print("PASS streaming, pause, seek and resume")
  }
}
