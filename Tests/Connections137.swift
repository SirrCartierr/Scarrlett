import Network
import SwiftUI

@main @MainActor struct ConnectionChecks {
  static func main() async throws {
    let key = "0123456789abcdefghijkl"
    let canonical = "https://open.spotify.com/playlist/" + key
    for raw in [
      canonical, canonical + "?si=test#invite", "spotify:playlist:" + key,
      "https://open.spotify.com/intl-fr/playlist/" + key + "/",
    ] {
      precondition(PlaylistLink(raw)?.id == key)
    }
    for raw in [
      "https://open.spotify.com.invalid/playlist/" + key,
      "https://open.spotify.com@invalid.org/playlist/" + key,
      "https://open.spotify.com/album/" + key, canonical + "/other", canonical + "%2F",
      "spotify:playlist:bad", "http://open.spotify.com/playlist/" + key,
    ] {
      precondition(PlaylistLink(raw) == nil)
    }
    print("PASS canonical, locale and URI playlist links, malformed link rejection")
    let file = Data(
      #"{"playlists":[{"name":"Sample","items":[{"track":{"trackName":"Fixture","artistName":"Test"}},{"episode":{}}]}]}"#
        .utf8)
    let imported = try TransferList.archive(file)
    precondition(imported.count == 1 && imported[0].tracks.count == 1)
    let archive = try TransferList.archive(Data(
      #"{"playlists":[{"name":"Été","items":[{"track":{"trackName":"Ångström","artistName":"一"}},{"track":{"trackName":"Zürich","artistName":"二"}}]}]}"#.utf8))
    precondition(archive.first?.name == "Été" && archive.first?.tracks.map(\.title) == ["Ångström","Zürich"])
    let request = "GET /spotify?code=test&state=match HTTP/1.1\r\n\r\n"
    precondition(LoginCallback.parse(request, path: "spotify", state: "wrong") == nil)
    precondition(LoginCallback.parse(request, path: "spotify", state: "match") == "test")
    precondition(
      LoginCallback.parse(
        "POST /brainz HTTP/1.1\r\n\r\nstate=match&access_token=abc%2Bdef", path: "brainz",
        state: "match") == "abc+def")
    print("PASS Spotify playlist file and both callback formats, rejected wrong state")
    URLProtocol.registerClass(MockListenTransport.self)
    let name = UUID().uuidString
    let d = UserDefaults(suiteName: name)!
    defer { d.removePersistentDomain(forName: name) }
    let p = Player(likes: Likes(d))
    let csv = Data(
      "\u{feff}Track Name,Artist Name(s),Album Name,Playlist Name\r\n\"Track, A\",Test,One,First\r\n\"Say \"\"Hi\"\"\",Test,Two,Second\r\n\"Track, A\",Test,One,First\r\n,Test,,First\r\n"
        .utf8)
    let groups = try TransferList.csv(csv, name: "File")
    precondition(
      groups.map(\.name) == ["First", "Second"] && groups[0].tracks.count == 2
        && groups[0].omitted == 1)
    precondition(
      groups[1].tracks.first?.title == "Say \"Hi\"" && groups[0].tracks[0].title == "Track, A")
    let semicolon = try TransferList.csv(
      Data("Title;Artist\n\"東京\nNight\";Été".utf8), name: "Unicode")
    precondition(semicolon.first?.tracks.first?.title == "東京\nNight")
    precondition((try? TransferList.csv(Data("A,B\n1,2".utf8), name: "bad")) == nil)
    let migration = Migration()
    migration.start(p)
    let recording = SavedRecording(
      LikedTrack(
        song: groups[0].tracks[0], source: "YouTube Music", uri: "abc12345678", file: nil,
        image: nil, albumID: nil, artistID: nil))!
    try await migration.prepare(groups + imported) { _ in [recording] }
    let link = PlaylistLink(canonical)!
    let metadata: ServiceJSON = [
      "owner": ["id": "owner"], "id": key, "name": "A", "items": ["total": 2],
      "images": [["url": "https://bad.invalid/cover"]],
    ]
    let preview = try PlaylistBridge.preview(link, ["id": "owner"], metadata)
    precondition(preview.image == nil && preview.count == 2)
    precondition((try? PlaylistBridge.preview(link, ["id": "other"], metadata)) == nil)
    let original = SongInfo(title: "Night", artist: "Test", album: "A", duration: 200)
    var version = original
    version.title = "Night (Live)"
    precondition(!TransferList.matches(original, version))
    version.title = "Night (Official Audio)"
    precondition(TransferList.matches(original, version))
    version.duration = 245
    precondition(!TransferList.matches(original, version))
    precondition(migration.review[0].recordings(unique: true).count == 1)
    print(
      "PASS ownership, restricted artwork URLs, version and duration matching, duplicate detection")
    precondition(
      p.library.mixes.isEmpty && migration.review.count == 3
        && migration.review[1].rows[0].recording == nil)
    migration.review[1].rows[0].recording = recording
    migration.save(p)
    precondition(p.library.mixes.count == 2 && migration.history.map(\.count) == [2, 1, 0])
    precondition(p.library.entries(p.library.mixes.first { $0.name == "First" }!.id).count == 2)
    let restored = Migration()
    restored.start(p)
    precondition(restored.history.count == 3)
    restored.clear()
    migration.start(p)
    precondition(migration.history.isEmpty && p.library.mixes.count == 2)
    print(
      "PASS guest multi-import, CSV quoting and Unicode, JSON, corrections, duplicate tracks, skipped rows and history"
    )
    let cancelled = Task { @MainActor in
      try await migration.prepare(groups) { _ in
        try await Task.sleep(for:.seconds(1))
        return [recording]
      }
    }
    await Task.yield()
    cancelled.cancel()
    do { try await cancelled.value; preconditionFailure("Expected cancellation") }
    catch is CancellationError {}
    precondition(migration.review.isEmpty && migration.progress == nil && p.library.mixes.count == 2)
    try await migration.prepare([groups[0]]) { _ in [recording] }
    migration.skipRepeats = true
    migration.save(p)
    precondition(migration.history.first?.count == 1 && migration.history.first?.skipped == 2)
    print("PASS cancellation and deduplicated guest save")
    let song = SongInfo(title: "Fixture", artist: "Test", album: "Sample", duration: 80)
    let item = Listen(id: UUID(), song: song, start: 100)
    let brainz = ListenAccount(token: "fixture", server: "https://mock.invalid")
    let user = try await brainz.verify()
    precondition(user == "test")
    for account in [brainz] {
      try await account.submit(item, live: true)
      try await account.submit(item, live: false)
    }
    URLProtocol.unregisterClass(MockListenTransport.self)
    print(
      "PASS simulated ListenBrainz token check and both submission formats")
    let id = UUID()
    var meter = PlayMeter()
    precondition(meter.sample(id, song, 0, true, 0).0 != nil)
    precondition(meter.sample(id, song, 10, true, 10).1 == nil)
    precondition(meter.sample(id, song, 65, true, 11).1 == nil)
    precondition(meter.sample(id, song, 65, false, 25).1 == nil)
    precondition(meter.sample(id, song, 10, true, 26).1 == nil)
    precondition(meter.sample(id, song, 40, true, 56).1 != nil)
    precondition(meter.sample(id, song, 80, true, 96).1 == nil)
    precondition(meter.sample(UUID(), song, 0, true, 97).0 != nil)
    for bad in [
      "http://example.com", "https://a:b@example.com", "https://example.com?url=1",
      "https://example.com#fragment",
    ] {
      precondition((try? ListenAccount.endpoint(bad)) == nil)
    }
    precondition((try? ListenAccount.endpoint("")) == "https://api.listenbrainz.org")
    print(
      "PASS listen thresholds, skips, pauses, duplicate prevention, repeats and server validation")
    p.info = song
    p.current = LikedTrack(
      song: song, source: "YouTube Music", uri: "example1234", file: nil,
      image: "https://i.ytimg.com/fixture")
    p.playing = true
    p.time = 4
    var o = PresenceOptions()
    precondition(PresenceCard(p, o).payload() == nil)
    o.enabled = true
    let visible = String(decoding: PresenceCard(p, o).payload()!, as: UTF8.self)
    precondition(
      visible.contains("Fixture") && visible.contains("buttons") && visible.contains("timestamps"))
    o.hidden = true
    precondition(String(decoding: PresenceCard(p, o).payload()!, as: UTF8.self) == "{\"type\":2}")
    p.playing = false
    o.hidden = false
    precondition(PresenceCard(p, o).payload() == nil)
    o.paused = true
    precondition(
      !String(decoding: PresenceCard(p, o).payload()!, as: UTF8.self).contains("timestamps"))
    print("PASS Discord opt-in, privacy, links and paused state")
    func tint(_ color: NSColor) -> Int {
      let image = NSImage(size: NSSize(width: 48, height: 48), flipped: false) { r in
        color.setFill()
        r.fill()
        return true
      }
      return DecodedArt.decode(image.tiffRepresentation!, limit: 960)!.accent
    }
    let blue = tint(.blue)
    let red = tint(.red)
    let green = tint(.green)
    precondition(
      blue & 255 > blue >> 16 && red >> 16 > red & 255 && (green >> 8) & 255 > green & 255)
    precondition(tint(.gray) == 0xf07b70 && tint(.clear) == 0xf07b70)
    p.accent = blue
    precondition(p.accent == blue)
    p.tintMode = "red"
    p.accent = green
    precondition(p.accent == 0xf07b70)
    p.customTint = 0x99aabb
    p.tintMode = "custom"
    precondition(Player(likes: Likes(d)).accent == 0x99aabb)
    p.tintMode = "art"
    precondition(p.accent == green)
    print("PASS cover extraction, monochrome fallback, fixed and restored custom tints")
    let remote = RemoteControls()
    remote.player = p
    p.control(.volume(30))
    remote.setDeck(true)
    let c = NWConnection(host: "127.0.0.1", port: 49371, using: .tcp)
    c.start(queue: .main)
    defer {
      c.cancel()
      remote.setDeck(false)
    }
    func write(_ line: String) {
      c.send(content: Data((line + "\n").utf8), completion: .idempotent)
    }
    write("Scarrlett Deck 1 135790")
    write("up")
    for _ in 0..<60 where !remote.deckRequest { try await Task.sleep(for: .milliseconds(50)) }
    precondition(remote.deckCode == "135790" && p.volume == 30)
    remote.approveDeck(true)
    write("up")
    for _ in 0..<60 where p.volume == 30 { try await Task.sleep(for: .milliseconds(50)) }
    precondition(p.volume == 35)
    remote.setDeck(false)
    write("up")
    try await Task.sleep(for: .milliseconds(150))
    precondition(p.volume == 35 && !remote.connected)
    print("PASS real loopback pairing, control, rejection before approval and shutdown")
  }
}
final class MockListenTransport: URLProtocol, @unchecked Sendable {
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() {
    let u = request.url!
    var bytes = request.httpBody ?? Data()
    if let stream = request.httpBodyStream {
      stream.open()
      defer { stream.close() }
      var buffer = [UInt8](repeating: 0, count: 4096)
      while true {
        let n = stream.read(&buffer, maxLength: 4096)
        if n <= 0 { break }
        bytes.append(contentsOf: buffer.prefix(n))
      }
    }
    let body = String(decoding: bytes, as: UTF8.self)
    var response = ""
    if u.host == "mock.invalid" {
      precondition(request.value(forHTTPHeaderField: "Authorization") == "Token fixture")
      if u.path == "/1/validate-token" {
        response = #"{"valid":true,"user_name":"test"}"#
      } else {
        precondition(u.path == "/1/submit-listens" && body.contains("Fixture"))
        precondition(body.contains("playing_now") != body.contains("listened_at"))
        response = #"{"status":"ok"}"#
      }
    } else {
      preconditionFailure()
    }
    client?.urlProtocol(
      self,
      didReceive: HTTPURLResponse(url: u, statusCode: 200, httpVersion: nil, headerFields: nil)!,
      cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(response.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }
  override func stopLoading() {}
}
