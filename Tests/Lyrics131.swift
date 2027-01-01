import SwiftUI
@main @MainActor struct Lyrics131 {
  static func main() async throws {
    _=NSApplication.shared
    let root=URL.temporaryDirectory.appending(path:UUID().uuidString)
    let name="test.lyrics."+UUID().uuidString
    let defaults=UserDefaults(suiteName:name)!
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer {defaults.removePersistentDomain(forName:name);try? FileManager.default.removeItem(at:root)}
    let p=Player(likes:Likes(defaults,directory:root),lyrics:LyricDepot(directory:root))
    let lead = Line(time:1,words:"one two",syllables:[
      .init(time:1.5,text:"one",end:1.85), .init(time:2,text:"two",end:2)])
    p.sheet = LyricSheet(lines:[lead, Line(time:3,words:"next")])
    precondition(p.lineIndex(at:1.49)==nil && p.lineIndex(at:1.5)==0)
    precondition(lead.cues[0].stop==1.85 && lead.cues[1].fraction(2.25)==0.5)
    precondition(p.lineIndex(at:3)==1 && p.lineIndex(at:1.1)==nil)
    print("PASS vocal onset, explicit end, incomplete tail and reverse seek")
    let live=SongInfo(title:"Example (Live Performances) | Vevo",artist:"One & Two",album:"",duration:669)
    precondition(live.bareTitle=="Example (Live Performances)" && live.edition.contains("live"))
    var alternate=live
    alternate.title="Example (Live)"
    precondition(live.searches.contains(where:{$0.0==alternate.title && $0.1=="One"}))
    precondition(live.recordingScore(alternate) != nil)
    alternate.title="Example"
    precondition(live.recordingScore(alternate)==nil)
    print("PASS live title variants and studio version rejection")
    for fallback in [false,true] {
      let restricted=LyricDepot(directory:root) { provider,_,_ in
        if provider=="music" {return .init(status:"Access restricted")}
        return fallback ? .init(plain:"Synthetic fixture",credit:"LRCLIB") : .init()
      }
      var final=LyricSheet()
      for await result in await restricted.listen(live,id:"TestVideo55",unison:false) {final=result.best}
      precondition(fallback ? final.credit=="LRCLIB" : final.status==LyricSheet.missing)
    }
    print("PASS provider refusal with fallback and no matching live version")
    let b=p.styles
    let id="Fixture0001"
    let song=SongInfo(title:"Synthetic",artist:"Fixture",album:"Test",duration:30)
    var order=LyricOrder()
    precondition(order.ordered.count==18 && order.active.count==15)
    for source in LyricSource.allCases {
      var sheet=LyricSheet(plain:"Fixture",credit:source.title,sourceVariant:source.rawValue)
      sheet.sourceVariant=source.rawValue
      order.disabled=[]
      precondition(order.rank(sheet)>0)
      order.disabled.insert(source.rawValue)
      precondition(order.rank(sheet)<0)
    }
    let depot=LyricDepot(directory:root){key,_,_ in
      if key=="music" {return .init(plain:"A",credit:"YouTube Music")}
      return .init(lines:[Line(time:1,words:"B")],credit:"LRCLIB")
    }
    order=LyricOrder()
    for expected in ["LRCLIB","YouTube Music","LRCLIB"] {
      var result=LyricSheet()
      for await hit in await depot.listen(song,id:id,unison:false,order:order){result=hit.best}
      precondition(result.credit==expected)
      if expected=="YouTube Music" {order.disabled.insert("YoutubePlain")}
      else {order.move(.YoutubePlain,-17)}
    }
    p.sheet=LyricSheet(lines:[Line(time:1,words:"abc"),Line(time:3,words:"xyz")])
    p.time=1.2
    precondition(p.active==0)
    b.options.shift=5
    precondition(p.active==nil)
    b.options.lines = -4
    b.options.words=2
    precondition(p.active==0 && abs(p.lyricTime-1.1)<0.0001)
    p.sheet=LyricSheet(lines:[Line(time:1,words:"a b",syllables:[.init(time:1,text:"a"),.init(time:2,text:"b")])])
    precondition(p.wordTimed && abs(p.lyricTime-0.5)<0.0001)
    p.offset=1
    precondition(abs(p.lyricTime-1.5)<0.0001)
    b.options.sources=order
    b.options.romanOnly=true
    b.style.show(roman:false,translation:true,language:"ja")
    b.commit()
    precondition(StyleBook(defaults).value==b.value)
    let encoded=try JSONEncoder().encode(b.value)
    let read=try JSONDecoder().decode(StyleBook.Collection.self,from:encoded)
    precondition(read==b.value)
    precondition(SettingItem.matches("portato")==[.providers])
    let second=name+".replica"
    let peerDefaults=UserDefaults(suiteName:second)!
    defer {peerDefaults.removePersistentDomain(forName:second)}
    let store=CollectionStore(directory:root.appending(path:"peer"),defaults:peerDefaults,owner:UUID())
    let peer=Player(library:store,likes:Likes(peerDefaults,directory:root.appending(path:"covers")))
    peer.sheet=LyricSheet(lines:[Line(time:1,words:"example")])
    peer.time=1.05
    let payload=CloudRow(key:"styles",revision:1,op:UUID(),value:.styles(read))
    try store.receive(SyncBatch(changes:[payload],conflicts:[]),sent:[])
    peer.restoreLibrary()
    precondition(peer.styles.options==b.options && peer.active==nil)
    precondition(StyleBook(peerDefaults).options==b.options && store.pending.isEmpty)
    peer.styles.options.quick=true
    peer.styles.commit()
    precondition(store.pending.contains{$0.key=="styles"} && !b.options.quick)
    print("PASS simulated signed-in receive, timing update and isolated local edits")
    print("PASS source priority, cache isolation, offset stacking, owner storage and style sync encoding")
  }
}
