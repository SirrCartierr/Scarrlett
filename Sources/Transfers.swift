import CryptoKit
import Network
import SwiftUI
import UniformTypeIdentifiers

typealias ServiceJSON = [String: Any]
func form138(_ fields: [String: String]) -> String {
  fields.map { k, v in
    k + "=" + (v.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
  }.joined(separator: "&")
}
@MainActor final class LoginCallback {
  var result: Result<String, Error>?
  static func parse(_ request: String, path: String, state: String) -> String? {
    let parts = request.components(separatedBy: "\r\n\r\n")
    guard parts.count >= 2, let first = parts[0].components(separatedBy: "\r\n").first else {
      return nil
    }
    let segments = first.split(separator: " ")
    guard segments.count == 3, let c = URLComponents(string: String(segments[1])),
      c.path == "/" + path
    else { return nil }
    var f = URLComponents()
    if path == "brainz" {
      if segments[0] == "GET",
        c.queryItems?.contains(where: { $0.name == "state" && $0.value == state }) == true,
        c.queryItems?.contains(where: { $0.name == "error" }) == true
      {
        return ""
      }
      guard segments[0] == "POST" else { return nil }
      guard let body = URLComponents(string: "?" + parts[1]) else { return nil }
      f = body
    } else {
      guard segments[0] == "GET" else { return nil }
      f = c
    }
    func field(_ key: String) -> String? { f.queryItems?.first { $0.name == key }?.value }
    guard field("state") == state else { return nil }
    return field(path == "brainz" ? "access_token" : "code") ?? ""
  }
  func receive(_ connection: NWConnection, _ data: Data, path: String, state: String) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { bytes, _, done, error in
      Task { @MainActor in
        var buffer = data
        if let bytes { buffer.append(bytes) }
        let req = String(decoding: buffer, as: UTF8.self)
        let split = req.components(separatedBy: "\r\n\r\n")
        let length =
          split[0].lowercased().components(separatedBy: "\r\n").first {
            $0.hasPrefix("content-length:")
          }.flatMap { Int($0.dropFirst(15).trimmingCharacters(in: .whitespaces)) } ?? 0
        if buffer.count < 32768 && error == nil && !done
          && (split.count < 2 || split[1].utf8.count < length)
        {
          self.receive(connection, buffer, path: path, state: state)
          return
        }
        let value = Self.parse(req, path: path, state: state)
        let response =
          "HTTP/1.1 200 OK\r\nContent-Type: text/plain\r\nCache-Control: no-store\r\nConnection: close\r\n\r\nReturn to Scarrlett to check your connection."
        connection.send(
          content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
        if let value, self.result == nil {
          self.result =
            value.isEmpty ? .failure(URLError(.userCancelledAuthentication)) : .success(value)
        }
      }
    }
  }
  func wait(_ url: URL, path: String, state: String) async throws -> String {
    let params = NWParameters.tcp
    params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: 43817)
    let listener = try NWListener(using: params)
    listener.newConnectionHandler = { c in
      c.start(queue: .main)
      DispatchQueue.main.asyncAfter(deadline: .now() + 8) { c.cancel() }
      Task { @MainActor in self.receive(c, Data(), path: path, state: state) }
    }
    listener.stateUpdateHandler = { phase in
      Task { @MainActor in
        switch phase {
        case .ready: NSWorkspace.shared.open(url)
        case .failed(let error): self.result = .failure(error)
        default: break
        }
      }
    }
    listener.start(queue: .main)
    defer { listener.cancel() }
    for _ in 0..<1800 {
      try await Task.sleep(for: .milliseconds(100))
      if let result {
        listener.cancel()
        NSApp.activate(ignoringOtherApps: true)
        try await Task.sleep(for: .milliseconds(150))
        return try result.get()
      }
    }
    throw URLError(.timedOut)
  }
}
struct Grant: Codable, Sendable {
  var access: String, refresh: String, expires: Date
  static let spotifyID = "313b01d08ae54a32a59c7090e8204803"
  @MainActor static func login(spotify: Bool) async throws -> Grant {
    let path = spotify ? "spotify" : "brainz"
    let state = UUID().uuidString
    let redirect = "http://127.0.0.1:43817/" + path
    let verifier = UUID().uuidString + UUID().uuidString
    let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
    var args = [
      "redirect_uri": redirect, "state": state,
      "client_id": spotify ? spotifyID : "UNv5Dmj0tQJBPwhbIjDpHEKv",
      "scope": spotify
        ? "playlist-read-private playlist-modify-private" : "profile listenbrainz:submit-listens",
      "response_type": spotify ? "code" : "token",
    ]
    if spotify {
      args["code_challenge_method"] = "S256"
      args["code_challenge"] = challenge
    } else {
      args["response_mode"] = "form_post"
    }
    let root =
      spotify
      ? "https://accounts.spotify.com/authorize?" : "https://metabrainz.org/oauth2/authorize?"
    let code = try await LoginCallback().wait(
      URL(string: root + form138(args))!, path: path, state: state)
    if !spotify { return Grant(access: code, refresh: "", expires: .distantFuture) }
    return try await exchange([
      "grant_type": "authorization_code", "code": code, "redirect_uri": redirect,
      "code_verifier": verifier,
    ])
  }
  @MainActor static func exchange(_ params: [String: String]) async throws -> Grant {
    var r = URLRequest(url: URL(string: "https://accounts.spotify.com/api/token")!)
    r.httpMethod = "POST"
    r.httpBody = Data(form138(params.merging(["client_id": spotifyID]) { $1 }).utf8)
    r.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    let json = try await send(r)
    guard let access = json["access_token"] as? String,
      let refresh = json["refresh_token"] as? String ?? params["refresh_token"]
    else { throw URLError(.userAuthenticationRequired) }
    return Grant(
      access: access, refresh: refresh,
      expires: Date().addingTimeInterval((json["expires_in"] as? Double ?? 3600) - 60))
  }
  @MainActor static func send(_ r: URLRequest) async throws -> ServiceJSON {
    var request = r
    request.cachePolicy = .reloadIgnoringLocalCacheData
    request.httpShouldHandleCookies = false
    let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirect())
    try Task.checkCancellation()
    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status),
      let obj = try? JSONSerialization.jsonObject(with: data) as? ServiceJSON
    else { throw NSError(domain: "Service", code: status) }
    return obj
  }
  @MainActor func identity() async throws -> String {
    var r = URLRequest(url: URL(string: "https://metabrainz.org/oauth2/userinfo")!)
    r.setValue("Bearer " + access, forHTTPHeaderField: "Authorization")
    let json = try await Self.send(r)
    guard
      let name = ["preferred_username", "username", "name", "sub"].compactMap({
        json[$0] as? String
      }).first
    else { throw URLError(.cannotParseResponse) }
    return name
  }
}
struct TransferList: Identifiable, Sendable {
  var omitted = 0
  let id: String, name: String
  var tracks: [SongInfo] = []
  static func archive(_ data: Data) throws -> [Self] {
    guard let obj = try JSONSerialization.jsonObject(with: data) as? ServiceJSON,
      let lists = obj["playlists"] as? [ServiceJSON]
    else { throw URLError(.cannotParseResponse) }
    return lists.compactMap { list in
      guard let name = list["name"] as? String, let items = list["items"] as? [ServiceJSON] else {
        return nil
      }
      let songs = items.compactMap { item -> SongInfo? in
        guard let t = item["track"] as? ServiceJSON, let song = t["trackName"] as? String,
          let artist = t["artistName"] as? String
        else { return nil }
        return SongInfo(
          title: song, artist: artist, album: t["albumName"] as? String ?? "", duration: 0)
      }
      return songs.isEmpty
        ? nil
        : Self(
          omitted: items.count - songs.count, id: UUID().uuidString,
          name: name.isEmpty ? "Imported playlist" : name, tracks: songs)
    }
  }
  static func score(_ a: SongInfo, _ b: SongInfo) -> Int? {
    func norm(_ s: String) -> String {
      s.folding(
        options: [.caseInsensitive, .diacriticInsensitive],
        locale: Locale(identifier: "en_US_POSIX")
      ).filter { $0.isLetter || $0.isNumber }
    }
    func core(_ title: String) -> String {
      norm(
        title.replacing(
          /(?i)\s*[\[(](official (music )?(video|audio)|lyrics?|feat\.? [^\])]+)[\])]\s*$/, with: ""
        ))
    }
    let title = core(a.title)
    guard !title.isEmpty, title == core(b.title), !norm(a.lead).isEmpty,
      norm(a.lead) == norm(b.lead)
    else { return nil }
    let timed = a.duration > 0 && b.duration > 0
    let gap = timed ? abs(a.duration - b.duration) : 0
    guard gap < 12 else { return nil }
    var rank = norm(a.title) == norm(b.title) ? 30 : 0
    if !a.album.isEmpty && norm(a.album) == norm(b.album) { rank += 18 }
    if norm(a.artist) == norm(b.artist) { rank += 8 }
    if timed { rank += 24 - Int(gap * 2) }
    return rank
  }
  static func matches(_ a: SongInfo, _ b: SongInfo) -> Bool { score(a, b) != nil }

}
@MainActor @Observable final class PlaylistBridge {
  var linkText = ""
  var preview: PlaylistPreview?
  var grant: Grant?
  var lists: [TransferList] = []
  let migration = Migration()
  var message = ""
  var busy = false
  var owner = ""
  var task: Task<Void, Never>?
  var pair: ConnectionPair?
  var query: ServiceJSON {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.sirrcartierr.scarrlett.spotify",
      kSecAttrAccount as String: owner,
    ]
  }
  private var loadedOwner: String?
  func start(_ p: Player) {
    migration.start(p)
    owner = p.library.owner?.uuidString ?? "guest"
  }
  private(set) var needsUnlock = false
  func restoreIfNeeded(_ p: Player, interactive: Bool = false) {
    let current = p.library.owner?.uuidString ?? "guest"
    guard loadedOwner != current || (interactive && needsUnlock) else { return }
    loadedOwner = current
    owner = current
    grant = nil
    if let pair, pair.enabled { grant = pair.record?.spotify; return }
    var q = query
    q[kSecReturnData as String] = true
    var data: CFTypeRef?
    let result = SavedAccess.read(q, &data, interactive: interactive)
    needsUnlock = result != errSecSuccess && result != errSecItemNotFound
    if result == errSecSuccess, let d = data as? Data {
      grant = try? JSONDecoder().decode(Grant.self, from: d)
    }
  }
  func save(_ g: Grant) throws {
    try Task.checkCancellation()
    if let pair, pair.enabled {
      guard var record = pair.record else { throw URLError(.userAuthenticationRequired) }
      record.spotify = g
      guard pair.write(record) else { throw URLError(.cannotWriteToFile) }
      grant = g
      return
    }
    let data = [kSecValueData as String: try JSONEncoder().encode(g)]
    var status = SecItemUpdate(query as CFDictionary, data as CFDictionary)
    if status == errSecItemNotFound {
      var q = query.merging(data) { $1 }
      q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
      status = SecItemAdd(q as CFDictionary, nil)
    }
    guard status == errSecSuccess else { throw URLError(.cannotWriteToFile) }
    grant = g
  }
  func disconnect() {
    let code: OSStatus
    if let pair, var record = pair.record {
      record.spotify = nil
      guard pair.write(record) else { return }
      code = errSecSuccess
    } else { code = SecItemDelete(query as CFDictionary) }
    guard code == errSecSuccess || code == errSecItemNotFound else {
      message = "Keychain unavailable"
      return
    }
    preview = nil
    linkText = ""
    grant = nil
    lists = []
    message = ""
  }
  func perform(_ operation: @escaping @MainActor () async throws -> Void) {
    guard !busy else { return }
    busy = true
    message = ""
    task = Task {
      defer {
        busy = false
        task = nil
      }
      do { try await operation() } catch let problem as PlaylistProblem {
        message = problem.localizedDescription
      } catch {
        let code = (error as NSError).code
        message =
          Task.isCancelled
          ? "Cancelled"
          : code == 403
            ? "Spotify access denied. Check the app’s invited users."
            : code == 429
              ? "Spotify limit reached. Try again later."
              : "Could not finish (\(code)). Check the account and connection."
      }
    }
  }
  func api(_ path: String, _ body: ServiceJSON? = nil) async throws -> ServiceJSON {
    try Task.checkCancellation()
    guard var g = grant, let url = URL(string: "https://api.spotify.com/v1/" + path) else {
      throw URLError(.userAuthenticationRequired)
    }
    if g.expires < Date() {
      g = try await Grant.exchange(["grant_type": "refresh_token", "refresh_token": g.refresh])
      try save(g)
    }
    var r = URLRequest(url: url)
    r.setValue("Bearer " + g.access, forHTTPHeaderField: "Authorization")
    if let body {
      r.httpMethod = "POST"
      r.setValue("application/json", forHTTPHeaderField: "Content-Type")
      r.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    return try await Grant.send(r)
  }
  func pages(_ path: String) async throws -> [ServiceJSON] {
    var all = [ServiceJSON]()
    while true {
      let page = try await api(path + "?limit=50&offset=" + String(all.count))
      guard let rows = page["items"] as? [ServiceJSON] else { throw URLError(.cannotParseResponse) }
      all += rows
      if rows.isEmpty || !(page["next"] is String) { return all }
    }
  }
  func refresh() async throws {
    let me = try await api("me")
    guard let id = me["id"] as? String else { throw URLError(.cannotParseResponse) }
    lists = try await pages("me/playlists").compactMap { row in
      guard (row["owner"] as? ServiceJSON)?["id"] as? String == id, let key = row["id"] as? String,
        let name = row["name"] as? String
      else { return nil }
      return TransferList(id: key, name: name)
    }
    if lists.isEmpty { message = "No playlists owned by this Spotify account." }
  }
  static func song(_ row: ServiceJSON) -> SongInfo? {
    guard let title = row["name"] as? String,
      let artist = (row["artists"] as? [ServiceJSON])?.first?["name"] as? String
    else { return nil }
    return SongInfo(
      title: title, artist: artist, album: (row["album"] as? ServiceJSON)?["name"] as? String ?? "",
      duration: (row["duration_ms"] as? Double ?? 0) / 1000)
  }
  func transfer(_ list: TransferList, export: Bool, p: Player) async throws {
    let profile = p.library.owner
    var songs = list.tracks
    var total = songs.count
    if songs.isEmpty && !export {
      let fetched = try await fetch(list)
      songs = fetched.tracks
      total = songs.count + fetched.omitted
    }
    if !export {
      guard !songs.isEmpty else {
        message = "No transferable tracks."
        return
      }
      migration.run { [migration] in
        try await migration.prepare([
          TransferList(omitted: total - songs.count, id: list.id, name: list.name, tracks: songs)
        ])
      }
      return
    }
    var uris = [String]()
    for (index, song) in songs.enumerated() {
      try Task.checkCancellation()
      message = "Matching \(index+1) of \(songs.count)"
      let query = song.title + " " + song.artist
      let hits = try await api("search?type=track&limit=5&" + form138(["q": query]))
      let tracks = (hits["tracks"] as? ServiceJSON)?["items"] as? [ServiceJSON] ?? []
      if let match = tracks.compactMap({ row -> (ServiceJSON, Int)? in
        guard let candidate = Self.song(row), let score = TransferList.score(song, candidate) else {
          return nil
        }
        return (row, score)
      }).max(by: { $0.1 < $1.1 })?.0, let uri = match["uri"] as? String,
        uri.hasPrefix("spotify:track:")
      {
        uris.append(uri)
      }
    }
    try Task.checkCancellation()
    guard p.library.owner == profile else { throw CancellationError() }
    let count = uris.count
    guard count > 0 else {
      message = "No matches. No playlist created."
      return
    }
    do {
      let new = try await api("me/playlists", ["name": list.name, "public": false])
      guard let id = new["id"] as? String else { throw URLError(.cannotParseResponse) }
      for i in stride(from: 0, to: uris.count, by: 100) {
        do {
          _ = try await api(
            "playlists/" + id + "/items", ["uris": Array(uris.dropFirst(i).prefix(100))])
        } catch {
          message = "Check the new Spotify playlist before retrying. Confirmed \(i) tracks."
          return
        }
      }
    }
    migration.record([
      TransferReceipt(name: list.name, count: count, skipped: total - count, export: true)
    ])
    message = "Copied \(count) · Skipped \(total-count)"
  }
}
struct SpotifyForm: View {
  let model: PlaylistBridge, p: Player
  @State private var selected = ""
  @State private var mode = 0
  var choices: [TransferList] {

    if mode == 0 { return model.lists }
    return p.library.mixes.map { mix in
      TransferList(
        id: mix.id.uuidString, name: mix.name,
        tracks: p.library.entries(mix.id).map { $0.recording.song })
    }
  }
  var body: some View {
    HStack {
      Label("Spotify", systemImage: "music.note.list").font(.headline)
      Spacer()
      if model.busy {
        ProgressView().controlSize(.small)
        Button("Cancel") { model.task?.cancel() }
      } else if model.needsUnlock {
        Button("Unlock Spotify…") { model.restoreIfNeeded(p, interactive: true) }
      } else if model.grant == nil {
        Button("Connect") {
          model.perform {
            try model.save(await Grant.login(spotify: true))
            try await model.refresh()
          }
        }
      } else {
        Button("Refresh") { model.perform { try await model.refresh() } }
        Button("Disconnect") { model.disconnect() }
      }
    }
    if model.grant == nil {
      Text("Direct access is limited to invited accounts.").font(.callout).foregroundStyle(
        .secondary)
    }
    if model.grant != nil {
      VStack(alignment: .leading, spacing: 10) {
        Picker("Transfer", selection: $mode) {
          if model.grant != nil {
            Text("From Spotify").tag(0)
            Text("To Spotify").tag(1)
          }

        }.pickerStyle(.segmented).labelsHidden().onChange(of: mode) { selected = "" }
        let rows = choices
        Picker("Playlist", selection: $selected) {
          Text("Choose a playlist").tag("")
          ForEach(rows) { Text($0.name).tag($0.id) }
        }.pickerStyle(.menu).foregroundStyle(.primary).colorScheme(.dark)
        if let list = rows.first(where: { $0.id == selected }) {
          Text(
            mode == 1
              ? "Search Spotify by title and artist and create a private playlist."
              : "Search YouTube Music by title and artist and create a Scarrlett playlist."
          ).font(.caption).foregroundStyle(.secondary)
          Button(mode == 1 ? "Export to Spotify" : "Import to Scarrlett") {
            let out = mode == 1
            model.perform { try await model.transfer(list, export: out, p: p) }
          }.disabled(mode == 1 && list.tracks.isEmpty)
        }
      }.disabled(model.busy || model.migration.busy || !model.migration.review.isEmpty)
    }
    if !model.message.isEmpty { Text(model.message).font(.callout) }
    Divider()
    if model.migration.review.isEmpty && !model.migration.busy {
      LinkPanel(model: model, p: p).disabled(model.busy)
    }
    TransferPanel(m: model.migration, p: p).disabled(model.busy)
    Color.clear.frame(height: 0).onChange(of: model.grant == nil, initial: true) { _, empty in
      mode = 0
      selected = ""
      if !empty && model.lists.isEmpty && !model.busy {
        model.perform { try await model.refresh() }
      }
    }
  }
}
