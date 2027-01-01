import SwiftUI

@main @MainActor struct Search143 {
  static func main() async throws {
    _ = NSApplication.shared
    let key = UUID().uuidString
    let storage = UserDefaults(suiteName: key)!
    defer { storage.removePersistentDomain(forName: key) }
    let p = Player(likes: Likes(storage))
    let d = p.browser
    d.loading = true
    func credit(_ id: String, _ title: String) -> MusicRows.Obj {
      ["text": title, "navigationEndpoint": ["browseEndpoint": ["browseId": id]]]
    }
    let row: MusicRows.Obj = [
      "videoId": "ABCDEFGHIJK", "title": ["runs": [["text": "Twin Stars"]]],
      "subtitle": ["runs": [credit("UC1", "North"), ["text": " & "], credit("UC2", "South")]],
    ]
    let sample = (1...10).map { i -> Line in
      let t=Double(i*8)
      return Line(time:t,words:"Test row \(i)",syllables:[.init(time:t,text:"Test"),.init(time:t+1,text:"row",end:t+2)])
    }
    let rich = LyricSheet(lines:sample,credit:"Fixture")
    for rate in [0.98,1.0,1.02] {
      var exact=LyricSheet(lines:sample,credit:"YouTube Music")
      for i in sample.indices { exact.lines[i].time=sample[i].time*rate-1 }
      let fixed=rich.aligned(to:exact)
      precondition(abs(fixed.lines[8].syllables[1].time-(73*rate-1))<0.001)
      for i in stride(from:0,to:10,by:2) { exact.lines[i].time+=3 }
      precondition(rich.aligned(to:exact).lines == sample)
    }
    print("PASS offset, drift and conflicting timestamps")
    let duet = MusicRows.row(row, parent: nil)!
    precondition(duet.credits.map(\.id) == ["UC1", "UC2"])
    precondition(duet.track?.artists?.map(\.id)==["UC1","UC2"])
    for (kind,id) in [(Kind.artist,"UC2"),(.album,"MPREedition")] {
      d.now=true
      d.openCredit(kind,title:"Test",id:id,track:duet.track)
      guard case .collection(let target)=d.path.last?.detail else { fatalError() }
      precondition(!d.now && target.kind==kind && target.id==id)
      d.back()
      d.openCredit(kind,title:"Test",id:nil,track:nil)
      precondition(d.path.last?.selectedKind==kind)
      d.back()
    }
    print("PASS separate artist and album routing and missing-ID searches")
    d.suggestions=[duet]
    precondition(d.suggestedArtists.map(\.id)==["UC1","UC2"])
    d.suggestions=[]
    precondition(d.suggestedArtists.isEmpty)
    print("PASS searchable artist credits and cleared suggestions")
    let misleading = MusicCard(
      id: "false", kind: .song, title: "Twin Stars North", subtitle: "Different artist", image: nil)
    precondition(Page.ranked([misleading, duet], query: "Twin Stars North").first?.id == duet.id)
    precondition(Page.ranked([duet, misleading, duet], query: "Twin Stars").count == 2)
    weak var oldPage: Page?
    for i in 0..<24 {
      d.push(.search("Term " + String(i)))
      if i == 0 { oldPage = d.path.last }
    }
    precondition(oldPage == nil && d.path.count == 8)
    print("PASS bounded navigation, released search page, title and credit ranking")
    let page = Page(.search("Twin Stars"))
    let songs =
      [duet]
      + (1..<1000).map { i in
        MusicCard.recording(
          .init(
            song: SongInfo(
              title: "Twin Stars • Version \(i)", artist: "North", album: "Night", duration: 180),
            source: "YouTube Music", uri: String(i), file: nil))
      }
    page.sections = [Shelf("Songs", songs), Shelf("Artists", duet.credits)]
    page.artist = duet.credits[0]
    page.loaded = true
    page.fetching = false
    d.path = [page]
    page.topSong = "66"
    page.selectedSong = "72"
    d.open(duet.credits[1], player: p)
    d.back()
    precondition(
      d.path.last === page && d.query == "Twin Stars" && page.topSong == "66"
        && page.selectedSong == "72")
    page.topSong = nil
    page.selectedSong = nil
    let strip = SleeveBrowser(
      p: p, cards: songs,
      selection: Binding(get: { page.selectedSong }, set: { page.selectedSong = $0 })
    ) { _ in preconditionFailure("Unexpected playback") }
    strip.move(-1)
    precondition(page.selectedSong == duet.id)
    strip.move(1002)
    precondition(page.selectedSong == "999")
    strip.move(-500)
    precondition(page.selectedSong == "499")
    precondition(p.upcoming.isEmpty && !p.playing)
    print("PASS cover movement, end clamps and unchanged queue")
    page.selectedSong = nil
    print("PASS duet parsing, artist navigation, search restoration")
    if CommandLine.arguments.contains("--live") {
      for term in ["Yellow Coldplay", "Coldplay", "Shallow Lady Gaga"] {
        let live = Page(.search(term))
        await live.load()
        let top = live.sections.first?.cards.first
        precondition(
          top?.kind == .song && live.artist?.id == top?.track?.artistID && live.artist != nil)
        precondition(live.artist?.title == (term == "Shallow Lady Gaga" ? "Lady Gaga" : "Coldplay"))
        print(
          term, top?.title ?? "-", top?.subtitle ?? "-", top?.track?.artistID ?? "-",
          live.artist?.title ?? "-", live.artist?.id ?? "-", live.popular.count, live.problem)
      }
      return
    }
    p.info = PreviewSong.info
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
        to: URL(fileURLWithPath: ".build/143-" + name + ".png"))
      win.contentView = nil
    }
    for mode in [false, true] {
      storage.set(mode, forKey: "browseCovers143")
      for w in [750, 1060] {
        try await shot(Deck(p: p), "search-\(mode)-\(w)", w, w == 750 ? 520 : 686)
      }
    }
    storage.set(false, forKey: "browseCovers143")
    let artistPage = Page(.collection(MusicCard(id:"UC1", kind:.artist, title:"North", subtitle:"", image:"")))
    artistPage.sections = [Shelf("Songs", songs), Shelf("Albums", [MusicCard(id:"album1",kind:.album,title:"Night",subtitle:"North",image:nil)])]
    artistPage.loaded = true
    artistPage.fetching = false
    d.path = [artistPage]
    for width in [750, 820, 930, 1060, 1096, 1300] {
      try await shot(Deck(p: p), "artist-\(width)", width, width == 1060 ? 686 : 520)
    }
    d.path = [page]
    page.artist = nil
    page.sections = []
    page.problem = true
    try await shot(Deck(p: p), "offline", 750, 520)
    page.problem = false
    try await shot(Deck(p: p), "empty", 750, 520)
    page.sections = [
      Shelf(
        "Songs",
        [
          .recording(
            LikedTrack(
              song: PreviewSong.info, source: "Local", uri: nil,
              file: URL(fileURLWithPath: "/fixture")))
        ])
    ]
    try await shot(Deck(p: p), "local", 750, 520)
    precondition(!p.playing && p.upcoming.isEmpty)
    d.select(.player)
    for w in [750, 820, 930, 1096, 1300, 1060] {
      try await shot(Deck(p: p), "player-\(w)", w, w == 1060 ? 686 : 520)
    }
    p.sheet = .init(lines: VersePreview.example, credit: "Timed example")
    storage.set(true, forKey:"cinematicLyrics")
    for width in [750,1060] {
      try await shot(Deck(p:p), "cinematic-\(width)",width,width == 750 ? 520 : 686)
    }
    storage.removeObject(forKey:"cinematicLyrics")
    d.select(.soundspace)
    for width in [750,1060,1300] {
      try await shot(Deck(p:p),"space-\(width)",width,width == 750 ? 520:686)
    }
    try await shot(Mini(p: p), "mini", 490, 98)
    print("PASS rendered search, covers, player and mini without starting playback")
  }
}
