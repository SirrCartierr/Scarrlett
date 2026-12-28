import AVFoundation

// Run the built-in piano track through the streaming resource loader.
@main @MainActor struct FullPlayback {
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
    // Simulate a decodable stream whose input becomes digital silence at 20 s.
    let cut=root.appending(path:"dropout.m4a")
    for channel in 0..<Int(format.channelCount) {
      let offset=Int(format.sampleRate*20)
      buffer.floatChannelData![channel].advanced(by:offset).update(repeating:0,count:Int(buffer.frameLength)-offset)
    }
    let damaged=try AVAudioFile(forWriting:cut,settings:encoded.fileFormat.settings)
    try damaged.write(from:buffer)
    damaged.close()
    let broken=try Data(contentsOf:cut)
    let domain=UUID().uuidString
    let defaults=UserDefaults(suiteName:domain)!
    defer { defaults.removePersistentDomain(forName:domain) }
    let p=Player(likes:Likes(defaults),resolve:{id in
      let url=URL(string:"https://example.invalid/preview?expire=4102444800")!
      let source=AudioSource(url:url,length:bytes.count,duration:6,readRange:{range in
        try await Task.sleep(for:.milliseconds(15))
        return bytes.subdata(in:range)
      })
      let partial=AudioSource(url:url,length:broken.count,duration:40,readRange:{range in
        try await Task.sleep(for:.milliseconds(15))
        return broken.subdata(in:range)
      })
      let doubled=AudioSource(url:url,length:broken.count,duration:20,readRange:{broken.subdata(in:$0)})
      return .init(files:id=="TestTrack01" ? [partial,source]:[doubled],playlist:nil)
    },artwork:{_ in nil})
    p.select("YouTube Music")
    p.online=false
    p.autoplay=false
    p.control(.volume(0))
    p.startClock()
    let track=LikedTrack(song:PreviewSong.info,source:"YouTube Music",uri:"TestTrack01",file:nil)
    var shorter=PreviewSong.info
    shorter.duration=20
    let next=LikedTrack(song:shorter,source:"YouTube Music",uri:"TestTrack02",file:nil)
    var boundaries=0,repairs=0
    p.trace={_,event in
      if event=="boundary" {boundaries+=1}
      if event=="silent stream recovery" {repairs+=1}
      print(event)
    }
    p.startCollection([track,next],at:track)
    for _ in 0..<600 where !p.playing {try await Task.sleep(for:.milliseconds(15))}
    guard p.playing else {print(p.error,p.status);exit(1)}
    defaults.set(4,forKey:"streamBoost")
    p.applyEffects()
    var furthest=0.0
    var audibleTail=false
    for _ in 0..<1150 {
      guard p.uri==track.uri else{break}
      furthest=max(furthest,p.time)
      if p.time>37,let processor=p.processor,processor.output.load(ordering:.relaxed)>0.000001 {audibleTail=true}
      try await Task.sleep(for:.milliseconds(50))
    }
    print("Furthest first track",furthest,"boundaries",boundaries,"next",p.uri ?? "-",p.error)
    guard audibleTail,repairs==1,furthest>39.65,boundaries==1,p.uri==next.uri else {exit(1)}
    let nextStart=Date()
    while Date().timeIntervalSince(nextStart)<45 && boundaries<2 {
      try await Task.sleep(for:.milliseconds(100))
    }
    let elapsed=Date().timeIntervalSince(nextStart)
    print("Second track ended after",elapsed)
    guard p.time>=19.8,elapsed>19,elapsed<22,boundaries==2,repairs==1 else {exit(2)}
    p.stop()
    print("PASS full AAC playback despite short duration metadata")
  }
}
