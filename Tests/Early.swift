import AVFoundation
@main @MainActor struct Early {
 static func now()->Double { ProcessInfo.processInfo.systemUptime }
 static func main() async throws {
   let catalog=try JSONDecoder().decode([LikedTrack].self,from:Data(contentsOf:URL(fileURLWithPath:".build/catalog-sample.json")))
   let songs=[1,12,27,2,13,28].map{catalog[$0]}
   let p=Player(lyrics:LyricDepot(directory:URL.temporaryDirectory.appending(path:UUID().uuidString)))
   p.select("YouTube Music");p.control(.volume(0));p.autoplay=false;p.online=true;p.unison=true;p.startClock()
   let origin=now()
   #if !BASE
   p.trace={ print(String(format:"%.3f",$0-origin),$1) }
   #endif
   for (i,song) in (Array(songs.prefix(5))+[songs[5],songs[4]]).enumerated() {
     let t=now()
     if i==0 { p.startCollection(Array(songs.prefix(5)),at:song) }
     else if i<5 { p.control(.next) }
     else if i==5 { p.playStream(song) }
     else { p.control(.previous) }
     print("action",i,song.song.title,"update",now()-t,p.uri ?? "-")
     while !p.playing && now()-t<65 && p.error.isEmpty { try await Task.sleep(for:.milliseconds(5)) }
     print("result",i,p.playing,p.uri ?? "-",now()-t,p.time,p.duration,p.error)
     guard p.playing && p.uri == song.uri else { print("failed on",i);exit(1) }
     if i<4 { try await Task.sleep(for:.seconds([2,5,15,30][i])) }
     else { try await Task.sleep(for:.seconds(1)) }
   }
   p.stop()
 }
}
