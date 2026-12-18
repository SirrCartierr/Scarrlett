import Foundation
@main @MainActor struct TransitionCheck {
  static func main() async throws {
    let tracks=try JSONDecoder().decode([LikedTrack].self,from:Data(contentsOf:URL(fileURLWithPath:".build/catalog-sample.json")))
    let songs=[1,12,27].map{tracks[$0]}
    let p=Player(lyrics:LyricDepot(directory:URL.temporaryDirectory.appending(path:UUID().uuidString)))
    p.select("YouTube Music"); p.control(.volume(0)); p.startClock()
    p.autoplay=false;p.online=true;p.unison=true
    p.startCollection(songs,at:songs[0])
    let start=Date()
    for (i,song) in songs.enumerated() {
      while p.uri != song.uri && Date().timeIntervalSince(start)<200 { try await Task.sleep(for:.milliseconds(20)) }
      let t=Date()
      var lyrics:Double?
      while Date().timeIntervalSince(t)<50 && !p.playing {
        if !p.sheet.empty && lyrics==nil { lyrics=Date().timeIntervalSince(t) }
        try await Task.sleep(for:.milliseconds(20))
      }
      print("Track",song.song.title,"audio",Date().timeIntervalSince(t),"lyrics",lyrics ?? -1,p.cacheHit,p.error)
      precondition(p.playing && p.uri==song.uri)
      if i<2 {
        try await Task.sleep(for:.seconds(4))
        p.seek(p.duration-22)
        try await Task.sleep(for:.seconds(15))
        print("warmed",p.prepared?.id ?? "-",p.time,p.status)
      }
    }
    p.stop()
  }
}
