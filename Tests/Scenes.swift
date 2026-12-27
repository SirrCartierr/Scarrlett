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
