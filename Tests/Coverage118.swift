import AVFoundation

// Explicitly invoked live diagnostic. Log metadata and timing only.
@main @MainActor struct CoverageCheck {
  nonisolated static let song=SongInfo(title:"Fly Away Pt. 2",artist:"Wale & Summer Walker",album:"Fly Away Pt. 2",duration:224)
  static func main() async throws {
    let ids=["7YkO0tNnvZM","kSWGPxFDCuk"]
    let dir=URL.temporaryDirectory.appending(path:UUID().uuidString)
    defer { try? FileManager.default.removeItem(at:dir) }
    let depot=LyricDepot(directory:dir)
    let p=Player(lyrics:depot,artwork:{_ in nil})
    p.select("YouTube Music");p.online=true;p.unison=true;p.autoplay=false;p.control(.volume(0));p.startClock()
    let start=ProcessInfo.processInfo.systemUptime
    p.trace={ t,e in print("player",String(format:"%.3f",t-start),e) }
    p.playStream(.init(song:song,source:"YouTube Music",uri:ids[0],file:nil))
    await withTaskGroup(of:Void.self) { group in
      group.addTask {
        let choice=await Catalog.better(song)
        print("Better Lyrics",choice.status,choice.quality,choice.lines.count)
        for id in ids {
          let x=LocalLyrics.read(id:id,song:song)
          print("Local",id,x.credit,x.lines.count,x.lines.filter{!$0.cues.isEmpty}.count)
          let u=await Catalog.unison(song,id:id)
          print("Unison by ID+fallback",id,u.status,u.quality)
        }
      }
      for id in ids {
        group.addTask {
          for await hit in await depot.listen(song,id:id,unison:true,better:true,local:true) {
            print("combined",id,hit.best.credit,hit.best.quality,hit.failure,hit.sheets.map{$0.credit})
          }
        }
        group.addTask {
          let s=await MusicLyrics.fetch(id)
          print("music",id,s.status,s.quality,s.lines.count,s.plain.count,s.valid(for:song))
        }
      }
      group.addTask {
        do {
          let tracks=try await MusicAPI.shared.get(.search("Wale Fly Away Pt 2",.song)).songs
          for t in tracks.prefix(5) { print("search",t.song.title,t.song.artist,t.song.duration,t.uri ?? "") }
        } catch { print("catalog",error.localizedDescription) }
      }
      group.addTask {
        for (name,artist) in [("Fly Away Pt. 2","Wale & Summer Walker"),("Fly Away Pt. 2","Wale"),("Fly Away","Wale"),("Fly Away Part 2","Wale")] {
          do {
            let results=try await Catalog.search(name,artist)
            print("LRCLIB",name,artist,results.count)
            for r in results.prefix(6) { print("result",r.id,r.trackName,r.artistName,r.duration ?? 0,r.sheet.quality,r.score(for:song) != nil) }
          } catch { print("LRCLIB error",error.localizedDescription);break }
        }
      }
      group.addTask {
        for artist in ["Wale & Summer Walker","Wale"] {
          do {
            let response=try await Catalog.get(Catalog.Response.self,"https://unison.betterlyrics.org/lyrics",["song":song.title,"artist":artist,"duration":"224"])
            print("Unison",artist,response?.data?.videoId ?? "none",response?.data?.format ?? "-")
          } catch { print("Unison error",error.localizedDescription);break }
        }
      }
    }
    for _ in 0..<150 {
      if p.time>1 && (!p.sheet.empty || p.sheet.status==LyricSheet.missing) || !p.error.isEmpty { break }
      try await Task.sleep(for:.milliseconds(100))
    }
    print("display",p.sheet.credit,p.sheet.quality,p.sheet.status,p.sheet.lines.count,"clock",p.time,p.error)
    p.stop()
    let fixture=URL(fileURLWithPath:".build/catalog-sample.json")
    guard let data=try? Data(contentsOf:fixture) else {return}
    var sample=try JSONDecoder().decode([LikedTrack].self,from:data)
    for query in ["Wale Fly Away Pt 2","Wale Fly Away","Clair de Lune Debussy instrumental","The Weeknd Save Your Tears remix","Adele Someone Like You live","SZA Kill Bill"] {
      if let t=try? await MusicAPI.shared.get(.search(query,.song)).songs.first {sample.append(t)}
    }
    var tested=Set<String>()
    for i in [0,1,3,30,8,9,10,11,12,13,22,25,27,28,29,32]+Array(min(33,sample.count)..<sample.count) {
      guard sample.indices.contains(i) else {continue}
      let t=sample[i]
      guard tested.insert(t.queueID).inserted else {continue}
      var final=LyricDepot.Result()
      let tick=Date()
      var latency:TimeInterval?
      for await hit in await depot.listen(t.song,id:t.queueID,unison:true,better:true,local:true) {
        final=hit
        if !hit.best.empty && latency==nil {latency=Date().timeIntervalSince(tick)}
      }
      print("AUDIT",t.song.title,t.song.artist,final.best.credit,final.best.quality,final.best.lines.count,final.failure,latency ?? -1,final.sheets.map{$0.credit},separator:"|")
    }
  }
}
