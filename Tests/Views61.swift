import SwiftUI

@main @MainActor struct Scenes {
  static var directory:URL { URL(fileURLWithPath:".build/check61/frames",isDirectory:true) }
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
    let domain=UUID().uuidString
    let d=UserDefaults(suiteName:domain)!
    defer {d.removePersistentDomain(forName:domain)}
    d.set(false,forKey:"motion")
    let p=Player(likes:Likes(d))
    p.select("Preview");p.browser.select(.player)
    pause(0.42);p.seek(10.1)
    let a=Accounts(guest:p)
    let deck=Deck(p:p,accounts:a).defaultAppStorage(d).environment(ConnectionHub())
    for w in [750,820,930,1096,1300,1060] {
      try shot("width-\(w)",deck,Double(w),w==1060 ? 686:520)
    }
    try shot("mini",Mini(p:p).defaultAppStorage(d),490,98)
    #if CANDIDATE
    d.set("Pill",forKey:"miniDesign")
    try shot("pill",Mini(p:p).defaultAppStorage(d),318,74)
    for page in [SettingsPage.equalizer,.sound,.mini,.playback] {
      a.selectSettings(page)
      try shot(page.rawValue,deck)
      if page == .playback {
        try shot("Playback-compact",deck,750,520)
        try shot("Playback-contrast",deck,1060,686,contrast:true)
      }
    }
    #endif
    print("PASS rendered windows")
  }
}
