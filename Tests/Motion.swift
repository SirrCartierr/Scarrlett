import SwiftUI

@main @MainActor struct MotionCheck {
  static func main() {
    let app=NSApplication.shared
    app.setActivationPolicy(.accessory)
    let parent=Bundle.main.bundleURL.deletingLastPathComponent()
    let log=parent.appending(path:"Motion.log")
    FileManager.default.createFile(atPath:log.path,contents:nil)
    if let out=try? FileHandle(forWritingTo:log) { dup2(out.fileDescriptor,1);dup2(out.fileDescriptor,2) }
    let p=Player()
    p.select("YouTube Music")
    let defaults=UserDefaults.standard
    defaults.set(true,forKey:"motion")
    let host=NSHostingView(rootView:Aura(p:p,look:.original))
    host.frame=NSRect(x:0,y:0,width:850,height:500)
    let window=NSWindow(contentRect:host.bounds,styleMask:[.titled,.closable],backing:.buffered,defer:false)
    window.title="Scarrlett • Motion check"
    window.contentView=host
    window.center();window.orderFrontRegardless()
    Task { @MainActor in
      @MainActor func sample(_ name:String)->Data {
        host.layoutSubtreeIfNeeded()
        let rep=host.bitmapImageRepForCachingDisplay(in:host.bounds)!
        host.cacheDisplay(in:host.bounds,to:rep)
        try? rep.representation(using:.png,properties:[:])?.write(to:parent.appending(path:name+".png"))
        return Data(bytes:rep.bitmapData!,count:rep.bytesPerRow*rep.pixelsHigh)
      }
      print("Visible",window.occlusionState.contains(.visible),"power saving",ProcessInfo.processInfo.economise,"playing",p.playing)
      try? await Task.sleep(for:.milliseconds(500))
      let a=sample("start")
      try? await Task.sleep(for:.seconds(2))
      let b=sample("flow")
      print("moving, bytes changing",zip(a,b).filter{$0 != $1}.count,"of",a.count)
      defaults.set(false,forKey:"motion")
      try? await Task.sleep(for:.milliseconds(500))
      let c=sample("freeze")
      try? await Task.sleep(for:.milliseconds(800))
      print("static",c==sample("still"))
      defaults.set(true,forKey:"motion")
      let deck=NSHostingView(rootView:Deck(p:p))
      deck.frame=NSRect(x:0,y:0,width:1060,height:686)
      window.setContentSize(deck.frame.size)
      window.contentView=deck
      window.center()
      try? await Task.sleep(for:.seconds(4))
      let image=deck.bitmapImageRepForCachingDisplay(in:deck.bounds)!
      deck.cacheDisplay(in:deck.bounds,to:image)
      try? image.representation(using:.png,properties:[:])?.write(to:parent.appending(path:"settled-home.png"))
      print("home",p.browser.home.count)
      fflush(nil)
      exit(0)
    }
    app.run()
  }
}
