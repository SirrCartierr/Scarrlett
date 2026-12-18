import SwiftUI

// Offline clock. Sample the shipping scroll view through a live SwiftUI host,
// including frames between cue changes, without a network or an audio device.
@main @MainActor struct MotionProof {
  static func scroll(_ root:NSView)->NSScrollView? {
    if let root=root as? NSScrollView { return root }
    for child in root.subviews { if let result=scroll(child) { return result } }
    return nil
  }
  static func main() throws {
    _=NSApplication.shared

    DispatchQueue.global().asyncAfter(deadline:.now()+25) { print("Timed out");exit(5) }
    let p=Player()
    let lines=(0..<24).map { Line(time:Double($0)*2,words:"Line \($0) under the skyline") }
    p.sheet = .init(lines:lines)
    p.styles.style=LyricStyle()
    p.time=8.5
    let host=NSHostingView(rootView:Karaoke(p:p,look:.original))
    host.frame=NSRect(x:0,y:0,width:428,height:318)
    let window=NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false)
    window.contentView=host
    window.backgroundColor = .black
    window.center()
    func wait(_ seconds:Double) {
      host.layoutSubtreeIfNeeded()
      RunLoop.main.run(until:Date().addingTimeInterval(seconds))
      host.layoutSubtreeIfNeeded()
      CATransaction.flush()
    }
    wait(0.35)
    guard let list=scroll(host) else { print("No AppKit scroll host");exit(2) }
    func y()->CGFloat { list.contentView.bounds.minY }
    print("Initial",y(),list.documentView?.frame.height ?? -1)
    func sample(_ mode:String,_ easing:String,_ travel:Double,_ bounce:Double=0,_ instant:Bool=false)->[CGFloat] {
      print("Start",mode,easing)
      var style=LyricStyle()
      style.follow=mode;style.easing=easing;style.travel=travel;style.bounce=bounce;style.instant=instant
      p.styles.style=style
      p.time=8.5
      wait(0.16)
      let base=y();print("Base",base)
      p.time=10.05
      let start=ProcessInfo.processInfo.systemUptime
      var points=[CGFloat]()
      for i in 1...20 {
        wait(max(0.001,Double(i)*0.05-(ProcessInfo.processInfo.systemUptime-start)))
        points.append(y()-base)
      }
      print(mode,easing,travel,bounce,instant,points.map{Int($0.rounded())})
      return points
    }
    let glide=sample("Glide","Soft",0.84)
    let line=sample("Line","Soft",0.84)
    let precise=sample("Glide","Precise",0.84)
    let fast=sample("Glide","Soft",0.2)
    let spring=sample("Glide","Spring",0.65)
    let bounce=sample("Glide","Spring",0.65,0.4)
    let instant=sample("Glide","Soft",0.84,0,true)
    let manual=sample("Manual","Soft",0.84)
    var positions=[CGFloat]()
    p.styles.style.follow="Line"
    for place in ["Top","Centre","Lower"] {
      p.styles.style.placement=place;wait(0.12);positions.append(y());print(place,y())
    }
    precondition(positions[0]>positions[1] && positions[1]>positions[2])
    let paused=y()
    wait(0.25)
    precondition(y()==paused)
    precondition(glide.last!>20 && line[4]>glide[4] && precise[4]>glide[4] && fast[4]>glide[4])
    precondition(bounce.max()!>spring.max()! && instant[1]==instant.last && manual.allSatisfy{$0==0})
    precondition(LyricStyle().travelTime(0.1)<0.1)
    p.select("Preview")
    p.volume=0
    p.styles.style=LyricStyle()
    wait(0.6)
    p.seek(8.25);wait(0.1)
    guard let preview=scroll(host) else { fatalError("Preview unavailable") }
    let initial=preview.contentView.bounds.minY
    p.seek(12.1); wait(0.1)
    let next=preview.contentView.bounds.minY
    precondition(p.active==3 && next>initial+20)
    for t in [16.01,24.1,4.01,32.3,8.25] { p.seek(t);wait(0.03) }
    wait(0.2)
    precondition(p.active==2 && abs(preview.contentView.bounds.minY-initial)<2)
    let before=p.sheetID
    p.control(.toggle);wait(0.25)
    let started=p.displayTime
    p.styles.style.highlight="Line"
    wait(0.2)
    let advanced=p.displayTime
    p.control(.toggle)
    print("Muted preview",started,advanced,"same sheet",p.sheetID==before)
    precondition(p.sheetID==before && advanced>started && !p.playing)
    print("Follow, easing, travel, bounce, instant, pause, manual and rapid seeks passed")
  }
}
