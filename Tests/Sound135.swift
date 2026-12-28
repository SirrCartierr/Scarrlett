import AVFoundation
@main @MainActor struct Sound135 {
  static func main() {
    let domain=UUID().uuidString
    let d=UserDefaults(suiteName:domain)!
    defer {d.removePersistentDomain(forName:domain)}
    let p=Player(likes:Likes(d))
    for v in [37,0,98] {
      p.control(.volume(v))
      let restored=Player(likes:Likes(d))
      restored.select("YouTube Music")
      precondition(restored.volume==v)
    }
    print("PASS volume persistence including mute")
    let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
    let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:480)!
    buffer.frameLength=480
    func measure(_ frequency:Float,_ level:Float,_ effects:[String:Int])->(Float,Float) {
      d.removePersistentDomain(forName:domain)
      for (key,value) in effects {d.set(value,forKey:key)}
      let state=StreamSound()
      state.configure(d)
      let fx=StreamProcessor(state)
      fx.prepare(format.streamDescription.pointee)
      let channels=buffer.floatChannelData!
      let wave=(0..<480).map{level*sin(2*Float.pi*frequency*Float($0)/48000)}
      for _ in 0..<350 {
        for i in 0..<480 {channels[0][i]=wave[i];channels[1][i] = -wave[i]}
        fx.render(UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList),480)
        precondition(channels[0][200] == -channels[1][200])
      }
      let db=10*log10(fx.output.load(ordering:.relaxed)/fx.input.load(ordering:.relaxed))
      let peak=fx.peak.load(ordering:.relaxed)
      print(frequency,effects,"gain dB",db,"peak",peak)
      return (db,peak)
    }
    for (hz,key) in [(100,"bass"),(1000,"mid"),(10000,"treble")] {
      precondition(measure(Float(hz),0.1,[key:6]).0>3)
      precondition(measure(Float(hz),0.1,[key:6,"eqDisabled":1]).0==0)
    }
    precondition(measure(1000,0.04,["streamNormalize":1]).0>5)
    precondition(measure(1000,0.7,["streamNormalize":1]).0 < -7)
    precondition(measure(1000,0.98,["streamBoost":6,"mid":12]).1<=0.981)
    precondition(abs(measure(1000,0.1,["streamBoost":6]).0-6)<0.1)
    print("PASS EQ, bypass, adaptive normalization, limiter and boost")
  }
}
