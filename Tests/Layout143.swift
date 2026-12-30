import SwiftUI

@main @MainActor struct Layout143 {
  static func main() async throws {
    _ = NSApplication.shared
    let key = UUID().uuidString
    let storage = UserDefaults(suiteName: key)!
    defer { storage.removePersistentDomain(forName: key) }
    let p = Player(likes: Likes(storage))
    let d = p.browser
    d.loading = true
    p.info = PreviewSong.info
    p.sheet = .init(lines: PreviewSong.lines, credit: "Test")
    p.time = 10.1
    storage.set(false, forKey: "motion")
    let hub = ConnectionHub()
    func shot<V: View>(_ v: V, _ name: String, _ width: Int, _ height: Int) async throws {
      let host = NSHostingView(
        rootView: v.environment(hub).defaultAppStorage(storage).environment(\.colorScheme, .dark))
      host.frame = NSRect(x: 0, y: 0, width: width, height: height)
      let win = NSWindow(
        contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
      win.appearance = NSAppearance(named: .darkAqua)
      win.contentView = host
      host.layoutSubtreeIfNeeded()
      try await Task.sleep(for: .milliseconds(450))
      host.layoutSubtreeIfNeeded()
      let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
      host.cacheDisplay(in: host.bounds, to: bitmap)
      try bitmap.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: ".build/layout143-" + name + ".png"))
      win.contentView = nil
    }

    d.select(.player)
    for w in [750, 820, 930, 1096, 1300, 1060] {
      try await shot(Deck(p: p), "player-\(w)", w, w == 1060 ? 686 : 520)
    }
    try await shot(Mini(p: p), "mini", 490, 98)
    let accounts = Accounts(guest: p)
    accounts.selectSettings(.connections)
    try await shot(Deck(p: p, accounts: accounts), "settings", 1060, 686)
    print("PASS playback widths, mini and settings")
  }
}
