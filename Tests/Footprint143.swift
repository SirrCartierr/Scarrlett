import AVFoundation
import SwiftUI

@main @MainActor struct Footprint {
  static func mb() -> Int {
    var i = task_vm_info_data_t()
    var n = mach_msg_type_number_t(MemoryLayout.size(ofValue: i) / 4)
    let capacity = Int(n)
    let status = withUnsafeMutablePointer(to: &i) { ptr in
      ptr.withMemoryRebound(to: integer_t.self, capacity: capacity) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n)
      }
    }
    precondition(status == KERN_SUCCESS)
    return Int(i.phys_footprint) / 1_048_576
  }
  static func main() async throws {
    _ = NSApplication.shared
    print("launch", mb())
    let p = Player(likes: Likes(UserDefaults(suiteName: UUID().uuidString)!))
    p.browser.loading = true
    p.info = PreviewSong.info
    let audio = try AVAudioPlayer(data: PreviewSong.audio())
    audio.volume = 0
    audio.numberOfLoops = -1
    precondition(audio.play())
    let host = NSHostingView(
      rootView: Deck(p: p).environment(ConnectionHub()).defaultAppStorage(p.library.defaults))
    host.frame = NSRect(x: 0, y: 0, width: 1060, height: 686)
    let win = NSWindow(
      contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
    win.contentView = host
    func scroll(_ view: NSView, offset: CGFloat) {
      if let pane = view as? NSScrollView, let doc = pane.documentView, doc.bounds.height > 1000 {
        pane.contentView.scroll(to: NSPoint(x: 0, y: offset))
        pane.reflectScrolledClipView(pane.contentView)
      } else {
        for child in view.subviews { scroll(child, offset: offset) }
      }
    }
    let cards = (0..<1000).map { k in
      MusicCard.recording(
        LikedTrack(
          song: SongInfo(title: "Song \(k)", artist: "Artist", album: "Album", duration: 180),
          source: "YouTube Music", uri: String(k), file: nil, image: "https://fixture.invalid/\(k)",
          artistID: "UC1"))
    }
    p.browser.home = Array(cards.prefix(100))
    p.browser.explore = Array(cards.suffix(100))
    p.browser.select(.player)
    try await Task.sleep(for: .seconds(120))
    print("playback", mb())
    var peak = mb()
    for cycle in 0..<10 {
      p.browser.select(.home)
      p.browser.push(.search("Song"))
      host.layoutSubtreeIfNeeded()
      try await Task.sleep(for: .milliseconds(250))
      for k in 0..<100 {
        _ = await CoverStore.shared.fetch(cards[k].image, pixels: 320)
        if k % 10 == 0 {
          scroll(host, offset: CGFloat(k * 64))
          try await Task.sleep(for: .milliseconds(60))
          host.layoutSubtreeIfNeeded()
          peak = max(peak, mb())
        }
      }
      p.browser.push(
        .collection(.init(id: "UC1", kind: .artist, title: "Artist", subtitle: "", image: nil)))
      try await Task.sleep(for: .milliseconds(200))
      p.browser.back()
      p.browser.back()
      try await Task.sleep(for: .milliseconds(400))
      print("cycle", cycle, mb())
      peak = max(peak, mb())
    }
    try await Task.sleep(for: .seconds(60))
    print("peak", peak, "settled", mb(), "audio", audio.isPlaying)
    win.contentView = nil
    audio.stop()
  }
}
