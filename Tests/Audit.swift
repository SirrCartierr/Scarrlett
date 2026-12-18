import Foundation
@main struct Audit {
  static func main() async throws {
    let tracks = try JSONDecoder().decode([LikedTrack].self,from:Data(contentsOf:URL(fileURLWithPath:".build/catalog-sample.json")))
    let depot = LyricDepot(directory:URL.temporaryDirectory.appending(path:UUID().uuidString))
    defer { try? FileManager.default.removeItem(at:depot.directory) }
    await withTaskGroup(of:Void.self) { group in
      for (i,t) in tracks.enumerated() {
        if i>=4 { await group.next() }
        group.addTask {
          let start = Date()
          var final = LyricDepot.Result(), first:Double?
          for await hit in await depot.listen(t.song,id:t.queueID,unison:true) {
            if first == nil && !hit.best.empty { first = Date().timeIntervalSince(start) }
            final = hit
          }
          let s=final.best
          precondition(s.empty || s.valid(for:t.song))
          var cached=false
          for await hit in await depot.listen(t.song,id:t.queueID,unison:true) {
            cached = hit.cached && hit.best.lines == s.lines && hit.best.plain == s.plain
          }
          print([String(i+1),t.song.title,t.song.artist,s.credit+s.status,String(s.quality),String(s.lines.count),String(format:"%.2f",first ?? -1),String(cached),final.sheets.map{$0.credit}.joined(separator:",")].joined(separator:"\t"))
        }
      }
    }
  }
}
