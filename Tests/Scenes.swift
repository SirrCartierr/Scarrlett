import SwiftUI

@main @MainActor struct Scenes {
  static var directory:URL { URL(fileURLWithPath:".build/v1/proof",isDirectory:true) }
  static func pause(_ seconds:Double) {
    RunLoop.main.run(until:Date().addingTimeInterval(seconds))
  }
  @discardableResult static func shot<V:View>(_ name:String,_ view:V,_ w:Double=1060,_ h:Double=686,delay:Double=0.36,contrast:Bool=false) throws ->NSBitmapImageRep {
    let host=NSHostingView(rootView:view)
    host.frame=NSRect(x:0,y:0,width:w,height:h)
    let window=NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false)
    window.appearance=NSAppearance(named:contrast ? .accessibilityHighContrastDarkAqua:.darkAqua)
    window.contentView=host
    host.layoutSubtreeIfNeeded()
    if delay>0 { pause(delay) }
    host.layoutSubtreeIfNeeded()
    let bitmap=host.bitmapImageRepForCachingDisplay(in:host.bounds)!
    host.cacheDisplay(in:host.bounds,to:bitmap)
    if !name.isEmpty {
      try bitmap.representation(using:.png,properties:[:])!.write(to:directory.appending(path:name+".png"))
    }
    window.contentView=nil
    return bitmap
  }
  static func main() throws {
    _=NSApplication.shared
    try FileManager.default.createDirectory(at:directory,withIntermediateDirectories:true)
    UserDefaults.standard.set(false,forKey:"motion")
    UserDefaults.standard.set(true,forKey:"lyricsVisible")
    let p=Player(lyrics:LyricDepot(directory:URL.temporaryDirectory.appending(path:UUID().uuidString)))
    p.styles.value = .init()
    #if !BASE && !OFFLINE
    p.select("YouTube Music")
    p.browser.loading=true
    try shot("01-first-frame",Deck(p:p),delay:0.015)
    p.browser.loading=false
    let task=Task { await p.browser.discover() }
    let deadline=Date().addingTimeInterval(20)
    while p.browser.home.isEmpty && Date()<deadline { pause(0.1) }
    print("catalogue",p.browser.home.count)
    try shot("02-home",Deck(p:p),delay:4)
    task.cancel()
    p.browser.home=[];p.browser.explore=[]
    p.browser.loading=true
    #endif
    p.browser.loading=true
    p.select("Preview")
    p.browser.select(.player)
    pause(0.42)
    p.seek(10.1)
    #if PREVIEW5
    let account=Accounts(guest:p)
    for width in [750,820,930,1096,1300] {
      try shot("width-"+String(width),Deck(p:p,accounts:account),Double(width),520)
    }
    #endif
    #if INTEGRATED
    let session=Accounts(guest:p)
    let deck=Deck(p:p,accounts:session).environment(ConnectionHub())
    session.selectSettings(.connections)
    try shot("discord138",ConnectionsView(p:p,item:.presence).environment(ConnectionHub()).padding().background(Color.black),440,1130)
    let transfers=ConnectionHub()
    let m=transfers.spotify.migration
    let track=SongInfo(title:"Evening Signal",artist:"Lake Avenue",album:"After Hours",duration:193)
    let match=SavedRecording(LikedTrack(song:track,source:"YouTube Music",uri:"abc12345678",file:nil,image:nil,albumID:nil,artistID:nil))
    m.review=[TransferReview(name:"Late night drive",omitted:0,rows:[MatchRow(source:track,recording:match),MatchRow(source:SongInfo(title:"Slow Roads",artist:"West Hill",album:"",duration:170))])]
    try shot("review139",ConnectionsView(p:p,item:.listens).environment(transfers).padding(24).background(Color.black),550,720)
    let demo=ConnectionHub()
    let demoURL=PlaylistLink("https://open.spotify.com/playlist/0123456789abcdefghijkl")!
    demo.spotify.grant=Grant(access:"fixture",refresh:"",expires:.distantFuture)
    demo.spotify.linkText=demoURL.url.absoluteString
    demo.spotify.preview=PlaylistPreview(link:demoURL,name:"Late night drive",count:47,image:nil)
    try shot("link140",LinkPanel(model:demo.spotify,p:p).frame(width:380).padding(20).environment(\.colorScheme,.dark).foregroundStyle(.white).buttonStyle(ConnectionButton()).background(Color.black),420,350)
    for w in [750,1060] {try shot("connections-"+String(w),deck,Double(w),w==750 ? 520:686)}
    for (name,rgb) in [("warm",0xe18771),("cool",0x719fe1),("fallback",0xf07b70)] {p.accent=rgb;try shot(name,deck)}
    p.accent=0xf07b70
    session.selectSettings(.profile)
    for width in [750,820,930,1096,1300,1060,1440] {
      try shot("embedded-"+String(width),deck,Double(width),width==1060 ? 686:width==1440 ? 900:520)
    }
    session.selectSettings(.lyrics)
    try shot("lyrics-wide",deck,1060,686)
    try shot("lyrics-compact",deck,750,520)
    for item in [SettingItem.companions,.trims,.providers] {
      let section=LyricSettings(p:p,item:item).buttonStyle(CollectionButton()).toggleStyle(.switch).padding(22).settingsGlass()
        .padding(20).foregroundStyle(.white).environment(\.colorScheme,.dark)
        .tint(Palette.champagne).background(Color(rgb:0x161214))
      try shot("lyrics-"+item.rawValue,section,560,item == .providers ? 1570:item == .trims ? 340:710)
    }
    session.selectSettings(.appearance)
    try shot("embedded-ms",deck.environment(\.locale,Locale(identifier:"ms")),930,520,contrast:true)
    session.settingsQuery="lyrics"
    try shot("embedded-search",deck,820,520)
    session.closeSettings()
    let active=NSHostingView(rootView:deck)
    let owner=NSWindow(contentRect:NSRect(x:0,y:0,width:1060,height:686),styleMask:[.titled],backing:.buffered,defer:false)
    owner.contentView=active
    p.startClock()
    p.control(.volume(0))
    p.seek(1)
    if !p.playing {p.control(.toggle)}
    for page in [SettingsPage.general,.appearance,.profile,.playback,.lyrics] {
      session.selectSettings(page)
      active.layoutSubtreeIfNeeded()
      pause(0.32)
      precondition(p.playing && session.showingSettings && p === session.player)
    }
    precondition(p.time>1.5)
    p.control(.next)
    pause(0.2)
    precondition(session.showingSettings && p.playing && p.time<1.5)
    session.closeSettings()
    precondition(p.browser.now && p.playing)
    p.control(.toggle)
    p.seek(10.1)
    owner.contentView=nil
    print("PASS embedded settings playback clock, skip and return")
    #endif
    try shot("mini",Mini(p:p),490,98)
    #if BASE
    try shot("03-before",Deck(p:p))
    #else
    try shot("04-after",Deck(p:p))
    try shot("05-compact",Deck(p:p),750,555)
    p.styles.apply(.velvet)
    p.styles.style.setColour(0xff648c,slot:1,accent:p.accent,theme:0xffffff)
    p.styles.style.travel=1.05
    p.styles.style.reading="Original"
    p.styles.style.languages=["ja":"Pronunciation"]
    p.styles.save("Midnight")
    try shot("06-midnight",Deck(p:p))
    try shot("07-colour",StyleEditor(p:p,book:p.styles,openPanel:"Colour").background(Color(rgb:0x1a1517)),448,634)
    p.sheet = .init(lines:VersePreview.example,credit:"Timed example")
    p.time=8.6
    try shot("08-japanese",Deck(p:p))
    try shot("09-languages",StyleEditor(p:p,book:p.styles,openPanel:"Languages").background(Color(rgb:0x1a1517)),448,634)
    p.sheet = .init(lines:PreviewSong.lines,credit:"Original lyrics")
    p.time=10.1
    p.styles.apply(.scarrlett)
    let covers:[(String,NSColor?)]=[("waves",nil),("black",.black),("bright",.init(white:0.985,alpha:1)),("saturated",.systemOrange)]
    for (tag,colour) in covers {
      if let colour {
        let image=NSImage(size:.init(width:400,height:400))
        image.lockFocus(); colour.setFill();NSRect(x:0,y:0,width:400,height:400).fill();image.unlockFocus()
        p.cover=image
      } else { p.cover=nil }
      let background=Aura(p:p,look:.original,nowPlaying:true)
      let a=try shot("",background,740,480,delay:0.18)
      let b=try shot("test-"+tag,background.overlay { Karaoke(p:p,look:.original).frame(width:420,height:390) },740,480)
      var changed=0,total=0
      for x in 150..<162 {
        for y in 36..<443 {
          var a1=[Int](repeating:0,count:4),b1=a1
          a.getPixel(&a1,atX:x,y:y); b.getPixel(&b1,atX:x,y:y)
          total+=1
          if a1 != b1 { changed+=1 }
        }
      }
      print(tag,"boundary changes",changed,"of",total)
      if tag=="bright" { try shot("10-high-contrast",Deck(p:p),900,620,contrast:true) }
    }
    #endif
  }
}
