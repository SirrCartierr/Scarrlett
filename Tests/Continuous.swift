import AVFoundation
@main @MainActor struct Continuous {
  static func main() async throws {
    let sample=try JSONDecoder().decode([LikedTrack].self,from:Data(contentsOf:URL(fileURLWithPath:".build/catalog-sample.json")))
    let songs=[1,12,27].map{sample[$0]}
    let p=Player(lyrics:LyricDepot(directory:URL.temporaryDirectory.appending(path:UUID().uuidString)))
    #if !BASE
    let origin=ProcessInfo.processInfo.systemUptime
    p.trace={print("trace", $0-origin,$1)}
    #endif
    p.select("YouTube Music")
    p.control(.volume(0))
    p.online=true; p.unison=true; p.autoplay=false; p.startClock()
    p.startCollection(songs,at:songs[0])
    var last="", previous="", count=0, mismatch=0, samples=0, buffering=0
    let start=Date()
    var first=false, timed=false
    while Date().timeIntervalSince(start)<780 {
      try await Task.sleep(for:.milliseconds(100))
      let stamp=Date().timeIntervalSince(start)
      if last != p.uri {
        last=p.uri ?? "";print("selected",last,stamp); first=false; timed=false
      }
      if !p.sheet.empty && !timed { print("lyrics",stamp,p.sheet.credit,p.cacheHit,p.sheet.lines.count); timed=true }
      if p.playing {
        if !first { first=true; count+=1;print("audio",stamp,p.time,p.duration) }
        samples+=1
        if p.active != p.sheet.lines.lastIndex(where:{$0.time <= p.time+p.offset}) { mismatch+=1 }
      } else if first && p.connecting { buffering+=1 }
      if p.status != previous { previous=p.status;print("change",stamp,previous,p.time,p.error) }
      if !p.playing && !p.connecting && (first || !p.error.isEmpty) { break }
    }
    print("finished",Date().timeIntervalSince(start),p.time,p.error,count,samples,mismatch,buffering)
    precondition(count == 3 && mismatch == 0 && p.time >= p.duration-0.1)
  }
}
