import AVFoundation

// Opt-in integration test. Uses an isolated executable's defaults and muted player.
// Requires live public YouTube Music recordings. Does not change system audio.
@main @MainActor struct LiveCheck {
  static func wait(_ seconds:Int = 35, _ condition:()->Bool) async -> Bool {
    for _ in 0..<(seconds*10) {
      if condition() { return true }
      try? await Task.sleep(for:.milliseconds(100))
    }
    return condition()
  }
  static func main() async throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let domain = "Scarrlett.test." + UUID().uuidString
    let storage = UserDefaults(suiteName: domain)!
    defer {
      try? FileManager.default.removeItem(at: directory)
      storage.removePersistentDomain(forName: domain)
    }
    let p = Player(likes:Likes(storage,directory:directory),lyrics:LyricDepot(directory:directory.appending(path:"lyrics")))
    p.select("YouTube Music")
    p.startClock()
    p.control(.volume(0))
    p.online = true
    p.unison = true
    p.autoplay = true
    let d = p.browser
    await d.discover()
    await d.charts()
    let focus = Page(.category("Focus"))
    await focus.load()
    print("Focus playlists",focus.sections.flatMap(\.cards).only(.playlist).count)
    precondition(!focus.sections.flatMap(\.cards).only(.playlist).isEmpty)
    let search = Page(.search("The Weeknd"))
    await search.load()
    let results = search.sections.flatMap(\.cards)
    print("Search",search.sections.map(\.title))
    let tracks = results.songs
    guard let first = d.home.songs.first,let trend = d.explore.songs.first,tracks.count > 3 else { print("missing data"); exit(1) }
    func verify(_ label:String,_ track:LikedTrack) async {
      let ok = await wait { p.time > 1.2 && p.playing }
      print(label,ok,p.info?.title ?? "",p.time,p.duration,"art",p.cover != nil,"error",p.error,"queue",p.suggested.count)
      guard ok,p.uri == track.uri else { print("Playback failed or advanced past unavailable recording"); exit(2) }
    }
    d.open(.recording(first),player:p)
    await verify("Home",first)
    let radio = await wait(20) { !p.suggested.isEmpty }
    guard radio,let auto = p.suggested.first else { print("No radio",p.radioMessage); exit(3) }
    let sheet = p.sheetID
    let start = p.time
    let queued = p.suggested.map(\.uri)
    d.select(.explore)
    d.push(.category("Study"))
    d.select(.player)
    d.select(.player)
    d.back()
    try await Task.sleep(for:.seconds(1))
    precondition(!d.now && d.path.last?.detail.title == "Study" && d.tab == .explore)
    precondition(p.time > start && p.playing && p.uri == first.uri && p.suggested.map(\.uri) == queued)
    print("Navigation preserved playback",p.time,"lyrics",p.sheet.credit,p.sheet.lines.count,"same sheet",sheet == p.sheetID)
    p.seek(p.duration-2.5)
    guard await wait(35, { p.uri == auto.uri }) else { print("End did not advance",p.error,p.status); exit(4) }
    await verify("Radio after end",auto)
    d.open(.recording(trend),player:p)
    await verify("Explore",trend)
    d.open(.recording(tracks[0]),player:p)
    await verify("Search",tracks[0])
    let hasArt = await wait(10) { p.cover != nil }
    precondition(hasArt)
    p.rate(1)
    guard let saved = p.likes.items.first else { exit(5) }
    precondition(p.likes.thumbnail(saved.song) != nil && p.rating == 1)
    p.enqueue(tracks[1])
    p.enqueue(tracks[2])
    p.enqueue(tracks[3],first:true)
    let sorted = p.upcoming.map(\.uri)
    p.control(.shuffle(true))
    precondition(p.upcoming.map(\.uri) != sorted && p.uri == saved.uri)
    p.control(.shuffle(false))
    precondition(p.upcoming.map(\.uri) == sorted)
    p.moveQueued(tracks[3].queueID,to:tracks[2])
    p.removeQueued(tracks[2])
    precondition(p.upcoming.first?.uri == tracks[1].uri)
    p.autoplay = false
    p.seek(p.duration-2)
    guard await wait(35, { p.uri == tracks[1].uri }) else { exit(6) }
    await verify("Up Next after end",tracks[1])
    p.clearQueue()
    p.revisit(saved)
    await verify("Liked Songs",saved)
    p.cycleRepeat()
    p.cycleRepeat()
    p.seek(p.duration-2)
    let repeated = await wait(20) { p.time < 5 && p.playing }
    print("Repeat One",repeated,p.time,p.status,p.error)
    guard repeated else { exit(7) }
    p.cycleRepeat()
    p.seek(p.duration-2)
    let stopped = await wait(15) { !p.playing && !p.connecting && p.time >= p.duration }
    print("Autoplay off stopped",stopped,p.time,p.error)
    p.rate(0)
    p.select("Local")
    guard stopped else { exit(8) }
  }
}
