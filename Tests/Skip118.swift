import AVFoundation

// Live, opt-in playback benchmark. Use the same ordered sample for both versions.
@main @MainActor struct LiveSkips {
  static func now()->Double { ProcessInfo.processInfo.systemUptime }
  static func main() async throws {
    let tracks=try JSONDecoder().decode([LikedTrack].self,from:Data(contentsOf:URL(fileURLWithPath:".build/catalog-sample.json")))
    guard tracks.count>=33 else {print("Need 33 catalogue tracks. Run Sample again.");return}
    let first=LikedTrack(song:.init(title:"Fly Away Pt. 2",artist:"Wale & Summer Walker",album:"Fly Away Pt. 2",duration:224),source:"YouTube Music",uri:"7YkO0tNnvZM",file:nil)
    let songs=[first]+[1,12,27,2,13,28,25,9,29,0,8,11,3,30,5,22,26,10,4,32].map{ tracks[$0] }
    let p=Player(artwork:{_ in nil})
    p.select("YouTube Music");p.control(.volume(0));p.online=false;p.autoplay=false;p.startClock()
    let origin=now()
    var staged=false
    p.trace={ t,e in
      if e=="staged" { staged=true }
      if !e.hasPrefix("waiting") { print(String(format:"%.3f",t-origin),e) }
    }
    func measure(_ i:Int,_ action:()->Void) async throws {
      let t=now()
      staged=false
      action()
      let requested=p.uri
      while !(p.playing && p.time>0) && now()-t<21 && p.error.isEmpty && p.uri==requested {
        try await Task.sleep(for:.milliseconds(5))
      }
      let ok=p.playing && p.time>0 && p.uri==requested && requested==songs[i].uri
      print("ACTION",i,requested ?? "-",ok,String(format:"%.4f",now()-t),p.time,p.error)
      let at=now()
      while ok && !staged && now()-at<1.1 && i<20 {try await Task.sleep(for:.milliseconds(25))}
    }
    try await measure(0){p.startCollection(songs,at:first)}
    for i in 1...20 { try await measure(i){p.control(.next)} }
    try await measure(19){p.control(.previous)}
    #if REAL_IDLE
    if p.playing {
      for _ in 0..<120 {if staged {break};try await Task.sleep(for:.milliseconds(25))}
      p.control(.toggle)
      let position=p.time
      let paused=Date()
      print("PAUSE",position,p.preparingID ?? "-")
      try await Task.sleep(for:.seconds(300))
      print("IDLE",Date().timeIntervalSince(paused),"drift",p.time-position)
      try await measure(20){p.control(.next)}
      try await Task.sleep(for:.seconds(3))
      print("after idle",p.time,p.playing)
    }
    #endif
    p.stop()
  }
}
