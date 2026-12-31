import SwiftUI

@main @MainActor struct AlbumFlowCheck {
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
    storage.set(true, forKey: "motion")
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
      try await Task.sleep(for: .seconds(2))
      host.layoutSubtreeIfNeeded()
      let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
      host.cacheDisplay(in: host.bounds, to: bitmap)
      try bitmap.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: ".build/albumflow-" + name + ".png"))
      win.contentView = nil
    }


    for count in 1...100 {
      for index in 0..<count {
        let slots=AlbumFlow.slots(count:count,center:index)
        precondition(slots.count==min(9,count) && Set(slots).count==slots.count)
        precondition(slots[min(4,(count-1)/2)]==index)
      }
    }
    for span in [750,1060,1334,1920,2560] {
      let radius=AlbumFlow.radius(CGFloat(span))
      let slots=AlbumFlow.slots(count:40,center:39,radius:radius)
      precondition(slots.count<=19 && slots[radius]==39 && Set(slots).count==slots.count)
    }
    var cards=(0..<20).map{MusicCard(id:String($0),kind:.album,title:"Album "+String($0),subtitle:"Test Artist",image:nil)}
    if CommandLine.arguments.contains("--live"),let hits=try? await MusicAPI.shared.get(.search("Coldplay",.album)),hits.count>8 {cards=hits}
    for w in [750,1060,1334] {
      d.homeAlbumID=cards[3].id
      let rail=Rail(p:p,shelf:Shelf("Recommended Albums",cards),canHide:true)
        .padding(20).foregroundStyle(.white).background(Color(rgb:0x18141d))
      try await shot(rail,"albums-\(w)",w,330)
    }
    precondition(p.upcoming.isEmpty && !p.playing)
    print("PASS recommended albums, wraparound, nine-cover bound, unchanged queue",cards[3].title)
  }
}
