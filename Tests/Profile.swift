import AppKit
import AVFoundation
import SwiftUI

@main @MainActor struct Profile {
  static func now() -> Double { ProcessInfo.processInfo.systemUptime }
  static func megabytes() -> Int {
    var info = mach_task_basic_info()
    var count = mach_msg_type_number_t(MemoryLayout.size(ofValue:info)/4)
    let result = withUnsafeMutablePointer(to:&info) {
      $0.withMemoryRebound(to:integer_t.self, capacity:Int(count)) {
        task_info(mach_task_self_,task_flavor_t(MACH_TASK_BASIC_INFO),$0,&count)
      }
    }
    return result == KERN_SUCCESS ? Int(info.resident_size)/1048576 : -1
  }
  static func main() {
    let app=NSApplication.shared
    if Bundle.main.bundleURL.pathExtension=="app" {
      let file=Bundle.main.bundleURL.deletingLastPathComponent().appending(path:Bundle.main.bundleURL.deletingPathExtension().lastPathComponent+".log")
      FileManager.default.createFile(atPath:file.path,contents:nil)
      if let log=try? FileHandle(forWritingTo:file) { dup2(log.fileDescriptor,1); dup2(log.fileDescriptor,2) }
      app.setActivationPolicy(.accessory)
    } else { app.setActivationPolicy(.prohibited) }
    Task { @MainActor in
      do { try await measure() } catch { print("Profile failed",error) }
      fflush(nil)
      exit(0)
    }
    app.run()
  }
  @MainActor final class FrameCounter:NSObject {
    var samples=[Double]()
    var last=0.0
    @objc func frame(_ link:CADisplayLink) {
      let t=ProcessInfo.processInfo.systemUptime
      if last > 0 { samples.append((t-last)*1000) }
      last=t
    }
  }
  static func measure() async throws {

    let p = Player(lyrics:LyricDepot(directory:URL.temporaryDirectory.appending(path:UUID().uuidString)))
    p.select("Preview")
    p.startClock()
    while p.audio == nil { try await Task.sleep(for:.milliseconds(20)) }
    p.control(.volume(0))
    p.seek(0)
    let host = NSHostingView(rootView:Deck(p:p))
    host.frame = NSRect(x:0,y:0,width:1060,height:686)
    let window = NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false)
    window.contentView = host
    let screen = NSScreen.main
    if screen != nil { window.center();window.orderFrontRegardless() }
    let frames=FrameCounter()
    let display=screen == nil ? nil:host.displayLink(target:frames,selector:#selector(FrameCounter.frame(_:)))
    print("Display",screen?.localizedName ?? "-", "maxHz",screen?.maximumFramesPerSecond ?? 0,"modeHz",CGDisplayCopyDisplayMode(CGMainDisplayID())?.refreshRate ?? 0)
    host.layoutSubtreeIfNeeded()
    #if !OFFLINE
    await p.browser.discover()
    await p.browser.charts()
    #endif
    try await Task.sleep(for:.seconds(3))
    let ram = megabytes()
    let start = now()
    p.control(.toggle)
    while p.audio?.currentTime == 0 && now()-start < 2 { try await Task.sleep(for:.milliseconds(2)) }
    print("Local start ms",Int((now()-start)*1000),"resident MB",ram)
    var work = [Double](), clicks = [Double](), gaps = [Double](), stops = 0
    var last=now(), lastTime=p.audio!.currentTime
    let tabs:[Destination] = [.home,.player,.explore,.library,.player]
    display?.add(to:.main,forMode:.common)
    for i in 0..<480 {
      let t = now()
      if i.isMultiple(of:24) { p.browser.select(tabs[(i/24)%5]) }
      if i.isMultiple(of:80) {
        window.setContentSize(NSSize(width:i.isMultiple(of:160) ? 800:1060,height:686))
      }
      if !p.browser.now && i.isMultiple(of:3) { scroll(host, delta:CGFloat(i%24)*20) }
      host.layoutSubtreeIfNeeded()
      CATransaction.flush()
      let elapsed = (now()-t)*1000
      work.append(elapsed)
      if i.isMultiple(of:24) { clicks.append(elapsed) }
      let a = p.audio!.currentTime
      if !p.audio!.isPlaying || (t-last > 0.04 && a<=lastTime) { stops+=1 }
      gaps.append((t-last)*1000)
      last=t;lastTime=a
      try await Task.sleep(for:.seconds(max(0.0002,1.0/60-(now()-t))))
    }
    display?.invalidate()
    print("20 tabs, 480 updates, local clock",p.audio!.currentTime,"wall",now()-start,"stops",stops,"end MB",megabytes())
    for (title,samples) in [("UI work",work),("Tab work",clicks),("Loop",Array(gaps.dropFirst())),("Display link",frames.samples)] where !samples.isEmpty {
      let v = samples.sorted()
      print(title,"p50",v[v.count/2],"p95",v[Int(Double(v.count)*0.95)],"max",v.last!,"over8.33",v.filter{$0>8.333}.count,"over16.67",v.filter{$0>16.667}.count,"over100",v.filter{$0>100}.count)
    }
    p.control(.toggle)
    fflush(nil)
    #if !OFFLINE
    p.select("YouTube Music")
    p.control(.volume(0))
    p.autoplay = false
    p.online = true
    p.unison = true
    let hits = try await MusicAPI.shared.get(.search("Teh Hijau Tulus",.song)).songs
    if let track = hits.first {
      let t = now()
      p.playStream(track)
      var lyric = 0.0, audio = 0.0
      for _ in 0..<900 {
        try await Task.sleep(for:.milliseconds(50))
        if !p.sheet.empty && lyric == 0 { lyric = now()-t }
        if p.playing && p.time > 0 && audio == 0 { audio = now()-t }
        if audio>0 && lyric>0 { break }
      }
      print("Stream",track.queueID,"audio s",audio,"lyric s",lyric,p.sheet.credit,p.error)
      p.select("Local")
    }
    #endif
  }
  static func scroll(_ view:NSView,delta:CGFloat) {
    if let scroll = view as? NSScrollView, let doc = scroll.documentView, doc.frame.height > scroll.frame.height {
      scroll.contentView.scroll(to:NSPoint(x:0,y:min(delta,doc.frame.height-scroll.frame.height)))
      scroll.reflectScrolledClipView(scroll.contentView)
    } else { for child in view.subviews { self.scroll(child,delta:delta) } }
  }
}
