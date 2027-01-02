import AVFoundation
@MainActor private final class TransportProbe:FilePlayback {
  var isPlaying=false
  var duration=40.0
  var currentTime=0.0
  var volume:Float=0
  func play()->Bool {isPlaying=true;return true}
  func pause(){isPlaying=false}
  func stop(){isPlaying=false;currentTime=0}
}
@main @MainActor struct Beta62 {
  static func main() async throws {
    let domain=UUID().uuidString
    let d=UserDefaults(suiteName:domain)!
    defer {d.removePersistentDomain(forName:domain)}
    let global=Array(repeating:2,count:10)
    d.set(global,forKey:"eq10")
    d.set([3,4],forKey:"trackEQ.invalid")
    precondition(ToneCurve(d,key:"invalid").bands==global)
    let p=Player(likes:Likes(d))
    d.set(true,forKey:"fadeToggle")
    p.source="Local"
    p.audio=TransportProbe()
    p.control(.volume(35))
    p.control(.toggle)
    try await Task.sleep(for:.milliseconds(350))
    precondition(p.playing)
    p.control(.toggle)
    try await Task.sleep(for:.milliseconds(60))
    p.stop()
    try await Task.sleep(for:.milliseconds(350))
    precondition(!p.playing && p.time==0 && p.audio?.volume==p.outputGain)
    print("PASS transport probe stop cancels pending pause")
    print("PASS invalid song EQ falls back to global curve")
    let browser=Discovery(d)
    for name in ["Drake","Coldplay","Taylor Swift"] {
      browser.query=name
      browser.suggest()
      for _ in 0..<120 {
        if browser.suggestedArtists.first?.image != nil {break}
        try await Task.sleep(for:.milliseconds(100))
      }
      guard let card=browser.suggestedArtists.first else {print("BLOCKED",name,"no suggestions");continue}
      guard let hits=try? await MusicAPI.shared.get(.search(name,.artist)) else {print("BLOCKED",name,"metadata");continue}
      let direct=hits.first{$0.title.lowercased()==name.lowercased()}
      print(name,"id matches",direct?.id==card.id,"portrait matches",card.image != nil && direct?.image==card.image)
    }
  }
}
