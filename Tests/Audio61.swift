import AVFoundation
@main @MainActor struct Audio61 {
  static func main(){
    let domain=UUID().uuidString
    let d=UserDefaults(suiteName:domain)!
    defer {d.removePersistentDomain(forName:domain)}
    let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:2)!
    let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:480)!
    buffer.frameLength=480
    let channels=buffer.floatChannelData!
    let state=StreamSound()
    let fx=StreamProcessor(state)
    func response(_ hz:Float)->Float {
      fx.prepare(format.streamDescription.pointee)
      var wet:Double=0,dry:Double=0
      for block in 0..<60 {
        for i in 0..<480 {
          let x=0.1*sinf(Float(i+block*480)*2 * .pi*hz/48000)
          channels[0][i]=x;channels[1][i]=0
          if block>40 {dry+=Double(x*x)}
        }
        fx.render(UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList),480)
        for i in 0..<480 {
          let y=channels[0][i]
          precondition(y.isFinite && channels[1][i]==0)
          if block>40 {wet+=Double(y*y)}
        }
      }
      return Float(10*log10(wet/dry))
    }
    let flat=[Int](repeating:0,count:10)
    d.set(flat,forKey:"eq10")
    d.set(true,forKey:"allowPeakBoost")
    for (i,hz) in ToneCurve.hz.enumerated(){
      var band=flat
      band[i]=6
      d.set(band,forKey:"trackEQ.test")
      state.configure(d,key:"test")
      let gain=response(hz)
      print(hz,gain)
      precondition(abs(gain-6)<0.25)
      state.configure(d,key:"other")
      precondition(abs(response(hz))<0.01)
    }
    d.set(false,forKey:"allowPeakBoost")
    state.configure(d,key:"test")
    precondition(abs(response(16000))<0.25)
    d.set(true,forKey:"mono")
    state.configure(d)
    fx.prepare(format.streamDescription.pointee)
    for _ in 0..<50 {
      for i in 0..<480 {channels[0][i]=0.2;channels[1][i]=0}
      fx.render(UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList),480)
    }
    precondition(abs(channels[0][479]-channels[1][479])<0.001)
    let p=Player(likes:Likes(d))
    p.control(.volume(60));p.switchCurve(true)
    precondition(abs(p.outputGain-0.6)<0.01)
    p.switchCurve(false)
    precondition(abs(p.outputGain-0.6)<0.01)
    let tracks=(0..<8).map{i in LikedTrack(song:SongInfo(title:"Test \(i)",artist:"Artist \(i%3)",album:"",duration:60),source:"YouTube Music",uri:String(format:"%011d",i),file:nil)}
    var queue=TrackQueue()
    queue.replace(Array(tracks.prefix(4)))
    var ids=Set<String>()
    queue.weave(Array(tracks.suffix(4)),existing:&ids,interval:2)
    precondition(queue.items.map(\.queueID)==[0,1,4,2,3,5].map{tracks[$0].queueID})
    queue.request(tracks[6],first:false,append:true)
    precondition(queue.items.last?.queueID==tracks[6].queueID)
    queue.request(tracks[7],first:true)
    precondition(queue.items.first?.queueID==tracks[7].queueID)
    print("PASS mono downmix, volume mapping, recommendation interval and queue placement")
    print("PASS ten bands, headroom, isolation and flat fallback")
  }
}
