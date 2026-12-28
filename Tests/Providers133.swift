import Foundation

// Public-domain text only. Temporary, single-provider runs prevent a fallback
// or previous cache entry from passing a live check.
@main struct Providers133 {
  static func main() async throws {
    guard ProcessInfo.processInfo.environment["SCARRLETT_LIVE_133"]=="1" else {return}
    let carol=SongInfo(title:"O Holy Night",artist:"Mariah Carey",album:"Merry Christmas",duration:267)
    var variant=carol
    variant.title+=" (Official Audio)"
    let community=SongInfo(title:"O Holy night",artist:"Tinashe",album:"Comfort & Joy",duration:228)
    var failures=[String]()
    for (key,song,id) in [("better",carol,"local"),("qq",carol,"local"),("unison",community,"Rwbe-slwyxM"),("unison",community,"local"),("better",variant,"local"),("qq",variant,"local")] {
      let dir=URL.temporaryDirectory.appending(path:UUID().uuidString)
      defer {try? FileManager.default.removeItem(at:dir)}
      var order=LyricOrder()
      order.disabled=Set(LyricSource.allCases.filter{$0.provider != key}.map(\.rawValue))
      let depot=LyricDepot(directory:dir)
      var result=LyricDepot.Result()
      for await update in await depot.listen(song,id:id,unison:true,force:true,better:true,order:order) {result=update}
      let best=result.best
      print(key,id,result.reports,best.lines.count,"lines",best.lines.flatMap(\.cues).count,"cues")
      if result.reports.count != 1 || LyricSource.identify(best)?.provider != key ||
         !best.valid(for:song) || best.lines.isEmpty || (key=="qq" && best.quality != 3) ||
         best.approximate != (key=="unison" && id=="local") {failures.append(key)}
    }
    if !failures.isEmpty {throw NSError(domain:failures.joined(separator:","),code:1)}
  }
}
