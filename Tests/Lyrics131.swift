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
    let b=p.styles
    let id="Fixture0001"
    let song=SongInfo(title:"Synthetic",artist:"Fixture",album:"Test",duration:30)
    var order=LyricOrder()
    precondition(order.ordered.count==18 && order.active.count==15)
    for version in [1,2] {
      for source in LyricSource.allCases {
        let text="""
        {"version":\(version),"video_id":"\(id)","set":{"sources":[{"provider":"\(source.rawValue)","language":"ja","unison":{"video_id":"\(id)","submitter":["Test","test"]},"lines":[{"start":1000,"dur":2000,"text":"猫","romanization":"neko","translations":[["en","cat"],["ms","kucing"]],"timed_roman":[{"start":1000,"dur":900,"text":"ne"},{"start":1900,"dur":1100,"text":"ko"}]}]}]}}
        """
        let gzip=Process(),input=Pipe(),output=Pipe()
        gzip.executableURL=URL(fileURLWithPath:"/usr/bin/gzip")
        gzip.arguments=["-c"];gzip.standardInput=input;gzip.standardOutput=output
        try gzip.run()
        input.fileHandleForWriting.write(Data(text.utf8));input.fileHandleForWriting.closeFile()
        let data=output.fileHandleForReading.readDataToEndOfFile()
        gzip.waitUntilExit()
        try data.write(to:root.appending(path:id+"-0.json.gz"))
        order.disabled=[]
        let result=LocalLyrics.read(id:id,song:song,folder:root,order:order)
        precondition(LyricSource.identify(result)==source)
        if source == .BinimumRich {
          var opts=LyricPreferences()
          opts.target="ms";opts.fallback="ja"
          precondition(opts.destination(for:"ms")=="ja")
          let rows=await CompanionTranslation.resolve(result.lines,options:opts,style:LyricStyle()).0
          let line=rows[0].displayed(only:true,style:LyricStyle())
          precondition(line.words=="neko" && line.cues.count==2 && line.translation=="kucing")
        }
        order.disabled=[source.rawValue]
        precondition(LocalLyrics.read(id:id,song:song,folder:root,order:order).empty)
      }
    }
    print("PASS both cache versions × 18 sources, switches, language and romanized timing")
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
