import AppKit
import AVFoundation

actor Attempts {
  private var count=0
  func next()->Int { count+=1; return count }
}
@main @MainActor struct Regression {
  static func main() async throws {
    let directory=URL.temporaryDirectory.appending(path:UUID().uuidString)
    let domain="Scarrlett.check."+UUID().uuidString
    let storage=UserDefaults(suiteName:domain)!
    defer {
      try? FileManager.default.removeItem(at:directory)
      storage.removePersistentDomain(forName:domain)
    }
    storage.set(1.25,forKey:"size")
    storage.set(false,forKey:"words")
    let b=StyleBook(storage)
    precondition(b.style.size==1.25 && b.style.highlight=="Line")
    b.apply(.velvet)
    b.style.languages=["ms":"Original","ja":"Pronunciation"]
    b.style.tones[1].rgb=0xff5577
    b.save("Midnight")
    b.commit()
    let original=b.value
    b.duplicate()
    b.save("Rose",rename:true)
    precondition(b.value.saved["Rose"] != nil && b.value.saved.count==2)
    b.delete()
    b.value=original
    b.commit()
    precondition(StyleBook(storage).value==original)
    print("Style storage, migration, language preferences, duplicate, rename, delete and rollback passed")
    let onset=LyricShape("River",cues:[.init(range:NSRange(location:0,length:5),start:1,stop:2)],width:240,size:40,style:b.style)
    func renderedAlpha(_ time:Double)->Int {
      let ctx=CGContext(data:nil,width:320,height:160,bitsPerComponent:8,bytesPerRow:1280,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
      ctx.translateBy(x:20,y:40)
      onset.sing(ctx,at:time,quiet:.init(),bright:.init(),lift:0,litOnly:false)
      let bytes=ctx.data!.assumingMemoryBound(to:UInt8.self)
      return stride(from:3,to:1280*160,by:4).reduce(0){$0+Int(bytes[$1])}
    }
    let levels=[0.999,1,1.25,1.75,2].map(renderedAlpha)
    precondition(zip(levels,levels.dropFirst()).allSatisfy{$0<$1})
    precondition(renderedAlpha(0.999)==levels[0])
    precondition((levels[1]-levels[0])*10 < levels[4]-levels[0])
    print("PASS rendered cue onset, progression and backward seek",levels)
    let scripts=["日本語の長い行を折り返して表示するテストです","مرحبا Hello 123 بالعالم","สวัสดีตอนเช้า","사랑하는 사람","清晨的太阳","Selamat pagi","Pagi yang indah","Canción café e\u{301}"]
    let rows=LyricLanguage.prepare(scripts.map{Line(time:0,words:$0)})
    precondition(!rows[0].pronunciation.isEmpty && rows[1].language=="ar" && rows[2].language=="th" && rows[3].language=="ko")
    for text in scripts {
      let l=Line(time:0,words:text,syllables:[.init(time:0,text:text,end:4)])
      for width in [130.0,630] {
        let shape=LyricShape(text,cues:l.cues,width:width,size:38,style:b.style)
        let total=shape.mask(at:4).reduce(0){$0+$1.width}
        let half=shape.mask(at:2).reduce(0){$0+$1.width}
        precondition(total>0 && abs(total/2-half)<0.001 && shape.mask(at:-1).isEmpty)
        if width<140 && text==scripts.first { precondition(shape.rows.count>1) }
        if text==scripts[1] {
          precondition(shape.rtl && shape.fragments.contains(where:{$0.rtl}) && shape.fragments.contains(where:{!$0.rtl}))
        }
      }
    }
    let reading=LyricLanguage.japanese("明日の空に広がる雲を見上げています")
    precondition(reading.contains("sora") && !reading.contains("míng"))
    let split=Line(time:0,words:"e\u{301}",syllables:[.init(time:0,text:"e",end:2)])
    precondition(split.cues.isEmpty)
    let companion=Line.read(#"<tt><body><p begin="0s" end="2s" xml:lang="ja">空<span ttm:role="x-translation">Sky</span><span ttm:role="x-roman">Sora</span></p></body></tt>"#)
    precondition(companion.first?.words=="空" && companion.first?.translation=="Sky" && companion.first?.pronunciation=="Sora")
    print("Eight script fixtures at two widths, mixed direction, glyph masks, composed marks and companions passed")
    let sample=SongInfo(title:"Studio Test",artist:"Original",album:"Test",duration:45)
    // A cancelled layout must never turn into a reusable blank result.
    let render=VerseLayout(),layoutKey=LyricTypes(UUID(),width:400,style:b.style)
    let fixture=LyricSheet(lines:PreviewSong.lines)
    let style=b.style
    let cancelled=Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return await render.layout(layoutKey,sheet:fixture,style:style)
    }
    _=await cancelled.value
    let retry=await render.layout(layoutKey,sheet:fixture,style:style)
    precondition(retry.count==fixture.lines.count && !retry.isEmpty)
    let song=SongInfo(title:"Fly Away Pt. 2",artist:"Wale & Summer Walker",album:"Fly Away Pt. 2",duration:224)
    for title in ["Fly Away Pt. 2","Fly Away Pt 2","Fly Away Part 2","Fly Away Pt. 2 (feat. Summer Walker)"] {
      let r=Recording(id:1,trackName:title,artistName:"Wale",albumName:song.album,duration:224,plainLyrics:"Fixture")
      precondition(r.score(for:song) != nil)
    }
    for title in ["Fly Away","Fly Away Pt. 2 (Remix)","Fly Away Part 2 - Live","Fly Away Pt. 2 (Acoustic)","Fly Away Pt. 2 (Clean)","Fly Away Pt. 2 (Explicit)"] {
      let r=Recording(id:1,trackName:title,artistName:song.artist,albumName:song.album,duration:224,plainLyrics:"Fixture")
      precondition(r.score(for:song)==nil)
    }
    let choices=LyricChoices(directory:directory.appending(path:"manual"))
    let songID="Fixture0001"
    choices.save(fixture,id:songID)
    let reopened=LyricChoices(directory:choices.directory)
    precondition(reopened.read(songID,song:song)?.lines==fixture.lines)
    precondition(reopened.read("Fixture0002",song:song)==nil)
    choices.save(nil,id:songID)
    precondition(reopened.read(songID,song:song)==nil)
    try FileManager.default.removeItem(at:choices.directory)
    print("Cancelled layout recovery, matching, edition isolation and saved lyric choices passed")
    let attempts=Attempts()
    let service:LyricDepot.Provider={ source,_,id in
      if source=="music" { return .init(plain:"Plain",credit:"YouTube Music") }
      precondition(source=="lrclib")
      if await attempts.next()==1 { return .init(status:"Lyrics service unavailable") }
      return .init(lines:[Line(time:1,words:id)],credit:"LRCLIB")
    }
    let depot=LyricDepot(directory:directory,provider:service)
    let one=await depot.listen(sample,id:"one",unison:false)
    let two=await depot.listen(sample,id:"one",unison:false)
    for stream in [one,two] {
      var best=LyricSheet()
      for await result in stream { best=result.best }
      precondition(best.credit=="LRCLIB")
    }
    let count=await attempts.next()
    precondition(count==3)
    let fresh=LyricDepot(directory:directory,provider:service)
    for await hit in await fresh.listen(sample,id:"one",unison:false) {
      precondition(hit.cached && hit.best.lines[0].words=="one")
    }
    let files=try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil)
    try Data([0xFF]).write(to:files[0])
    let corrupt=LyricDepot(directory:directory,provider:service)
    var rebuilt=LyricSheet()
    for await hit in await corrupt.listen(sample,id:"one",unison:false) {
      precondition(!hit.cached && hit.best.valid(for:sample))
      rebuilt=hit.best
    }
    precondition(rebuilt.credit=="LRCLIB" && rebuilt.lines.first?.words=="one")
    let stale=try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil).first!
    var document=try JSONSerialization.jsonObject(with:Data(contentsOf:stale)) as! [String:Any]
    document["date"]=Date().addingTimeInterval(-4000).timeIntervalSinceReferenceDate
    let prior=try JSONSerialization.data(withJSONObject:document)
    try prior.write(to:stale)
    let partial=LyricDepot(directory:directory) { source,_,_ in
      source=="music" ? .init(plain:"Shorter fallback",credit:"YouTube Music"):.init()
    }
    for await hit in await partial.listen(sample,id:"one",unison:false) {
      precondition(hit.best.credit=="LRCLIB" && hit.cached)
    }
    let retained=try Data(contentsOf:stale)
    precondition(prior==retained)
    document["date"]=Date().addingTimeInterval(-90000).timeIntervalSinceReferenceDate
    try JSONSerialization.data(withJSONObject:document).write(to:stale)
    let expired=LyricDepot(directory:directory,provider:service)
    for await hit in await expired.listen(sample,id:"one",unison:false) {precondition(!hit.cached)}
    let progressive=LyricDepot(directory:directory) { source,_,_ in
      if source=="music" {return .init(plain:"Plain example",credit:"YouTube Music")}
      if source=="better" {
        try? await Task.sleep(for:.milliseconds(90))
        return .init(lines:PreviewSong.lines,credit:"Better Lyrics")
      }
      return .init()
    }
    var sequence=[Int]()
    for await hit in await progressive.listen(sample,id:"upgrade",unison:true,better:true) {sequence.append(hit.best.quality)}
    precondition(sequence.first==1 && sequence.last==3)
    print("Expired cache, early plain delivery and word timing upgrade passed")
    let absent=LyricDepot(directory:directory) { _,_,_ in .init() }
    for await hit in await absent.listen(sample,id:"absent",unison:false) { precondition(hit.failure==LyricSheet.missing) }
    print("In-flight coalescing, recovery, timed priority, unavailable state, disk reload and corrupt cache passed")
    let delayed=LyricDepot(directory:directory) { source,_,id in
      guard source=="music" else { return .init() }
      try? await Task.sleep(for:.milliseconds(id.hasSuffix("0") ? 220:100))
      return .init(lines:[Line(time:1,words:id),Line(time:10,words:"Next")],credit:"YouTube Music")
    }
    let p=Player(likes:Likes(storage,directory:directory),lyrics:delayed,artwork:{ path in
      let first=path.contains("Take0")
      try? await Task.sleep(for:.milliseconds(first ? 150:270))
      let c=CGContext(data:nil,width:2,height:2,bitsPerComponent:8,bytesPerRow:8,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
      return .init(image:c.makeImage()!,accent:first ? 0xffaaaa:0xaaaaff)
    })
    p.select("YouTube Music")
    p.online=true; p.unison=false; p.autoplay=false
    func track(_ n:Int)->LikedTrack {
      .init(song:sample,source:"YouTube Music",uri:"CheckTake0\(n)",file:nil,image:"https://example.invalid/Take\(n)")
    }
    for n in [0,1,2,3,4,5,6,7,8,9,0] {
      p.playStream(track(n)); p.stop()
      precondition(p.sheet.lines.isEmpty && p.cover==nil)
      try await Task.sleep(for:.milliseconds(15))
    }
    try await Task.sleep(for:.milliseconds(600))
    // CheckTake00 adds 28 to each artwork channel with saturation.
    precondition(p.uri==track(0).uri && p.sheet.lines.first?.words==track(0).uri && p.accent==0xffc6c6 && !p.playing)
    let id=p.sheetID
    p.adjust(0.5);p.seekLyric(p.sheet.lines[1])
    precondition(p.time==9.5 && p.active==1)
    p.seek(2);precondition(p.active==0)
    p.enqueue(track(1)); p.enqueue(track(2)); p.enqueue(track(3))
    p.control(.shuffle(true))
    let top=p.upcoming[0],below=p.upcoming[2]
    p.moveQueued(top.queueID,to:below)
    p.control(.shuffle(false))
    let order=p.upcoming.map(\.queueID)
    precondition(order.firstIndex(of:top.queueID)! == order.firstIndex(of:below.queueID)!+1)
    for preset in LyricStyle.Preset.allCases {
      p.styles.apply(preset)
      p.browser.select(.player);p.browser.select(.player);p.browser.back()
      precondition(p.active==0 && p.time==2 && p.offset==0.5 && p.sheetID==id && p.upcoming.map(\.queueID)==order)
    }
    p.playStream(track(1));p.stop();p.playStream(track(0));p.stop()
    precondition(p.offset==0.5)
    p.adjust(0)
    p.select("Local")
    print("Delayed artwork and lyrics over ten rapid skips, Stop, offset seek, shuffled edits and all presets passed")
  }
}
