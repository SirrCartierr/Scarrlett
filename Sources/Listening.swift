import CryptoKit
import Security
import SwiftUI

struct Listen: Codable, Identifiable, Sendable {
  let id: UUID, song: SongInfo, start: Int
}
struct PlayMeter {
  var selection: UUID?, last = 0.0, clock = 0.0, seconds = 0.0, sent = false
  var listen: Listen?
  mutating func sample(
    _ id: UUID, _ song: SongInfo?, _ time: Double, _ playing: Bool, _ now: Double
  ) -> (Listen?, Listen?) {
    if selection != id {
      self = Self()
      selection = id
    }
    defer {
      last = time
      clock = now
    }
    guard playing, let song, !song.artist.isEmpty, !song.title.isEmpty else { return (nil, nil) }
    if listen == nil {
      listen = Listen(id: UUID(), song: song, start: Int(Date().timeIntervalSince1970))
      return (listen, nil)
    }
    let delta = time - last
    let elapsed = now - clock
    if delta > 0 && elapsed > 0 && delta <= elapsed + 0.25 { seconds += min(delta, elapsed) }
    if !sent && song.duration > 30 && seconds >= min(240, song.duration / 2) {
      sent = true
      return (nil, listen)
    }
    return (nil, nil)
  }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URL,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) { completionHandler(nil) }
}

struct ListenAccount: Codable, Sendable {
  var key = ""
  var secret = ""
  var token = ""
  var server = ""
  var name = ""
  static func endpoint(_ raw: String) throws -> String {
    let address = raw.isEmpty ? "https://api.listenbrainz.org" : raw
    guard let u = URLComponents(string: address), u.scheme == "https", let host = u.host,
      !host.isEmpty,
      u.user == nil, u.password == nil, u.fragment == nil, u.query == nil, u.url != nil
    else { throw URLError(.badURL) }
    return address.hasSuffix("/") ? String(address.dropLast()) : address
  }
  private func request(_ url: String, body: Data? = nil, last: Bool = false) async throws
    -> [String: Any]
  {
    guard let address = URL(string: url) else { throw URLError(.badURL) }
    var r = URLRequest(
      url: address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
    r.httpShouldHandleCookies = false
    if !last { r.setValue("Token " + token, forHTTPHeaderField: "Authorization") }
    if let body {
      r.httpMethod = "POST"
      r.httpBody = body
      r.setValue(
        last ? "application/x-www-form-urlencoded" : "application/json",
        forHTTPHeaderField: "Content-Type")
    }
    try Task.checkCancellation()
    let (data, res) = try await URLSession.shared.data(for: r, delegate: NoRedirect())
    guard let h = res as? HTTPURLResponse, (200..<300).contains(h.statusCode),
      let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      json["error"] == nil
    else { throw URLError(.badServerResponse) }
    return json
  }
  func verify() async throws -> String {
    let result = try await request(server + "/1/validate-token")
    guard result["valid"] as? Bool == true, let user = result["user_name"] as? String else {
      throw URLError(.userAuthenticationRequired)
    }
    return user
  }
  private func last(_ method: String, _ params: [String: String]) async throws -> [String: Any] {
    var fields = params
    fields["method"] = method
    fields["api_key"] = key
    let input = fields.keys.sorted().map { $0 + fields[$0]! }.joined() + secret
    fields["api_sig"] = Insecure.MD5.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }
      .joined()
    fields["format"] = "json"
    let form = fields.map {
      $0.key + "=" + ($0.value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
    }.joined(separator: "&")
    return try await request(
      "https://ws.audioscrobbler.com/2.0/", body: Data(form.utf8), last: true)
  }
  func authorize() async throws -> Self {
    var copy = self
    if token.isEmpty {
      guard let t = try await last("auth.getToken", [:])["token"] as? String else {
        throw URLError(.cannotParseResponse)
      }
      copy.token = t
    } else {
      guard
        let session = try await last("auth.getSession", ["token": token])["session"]
          as? [String: Any],
        let k = session["key"] as? String, let n = session["name"] as? String
      else { throw URLError(.userAuthenticationRequired) }
      copy.name = n
      copy.token = k
    }
    return copy
  }
  func submit(_ item: Listen, live: Bool) async throws {
    let s = item.song
    if server.isEmpty {
      var fields = ["artist": s.artist, "track": s.title, "sk": token]
      if !s.album.isEmpty { fields["album"] = s.album }
      if !live { fields["timestamp"] = String(item.start) }
      let result = try await last(live ? "track.updateNowPlaying" : "track.scrobble", fields)
      if !live {
        let attrs = (result["scrobbles"] as? [String: Any])?["@attr"] as? [String: Any]
        guard String(describing: attrs?["accepted"] ?? "") == "1" else {
          throw URLError(.badServerResponse)
        }
      }
    } else {
      var metadata = ["artist_name": s.artist, "track_name": s.title]
      if !s.album.isEmpty { metadata["release_name"] = s.album }
      var entry: [String: Any] = ["track_metadata": metadata]
      if !live { entry["listened_at"] = item.start }
      let payload: [String: Any] = [
        "listen_type": live ? "playing_now" : "single", "payload": [entry],
      ]
      let result = try await request(
        server + "/1/submit-listens", body: JSONSerialization.data(withJSONObject: payload))
      guard result["status"] as? String == "ok" else { throw URLError(.badServerResponse) }
    }
  }
}

@MainActor @Observable final class ListeningService {
  var status = ""
  var user = ""
  var busy = false
  private var account: ListenAccount?
  private var pending: ListenAccount?
  private var defaults: UserDefaults?
  private var identifier = ""
  private var auth: Task<Void, Never>?
  private var sender: Task<Void, Never>?
  private var live: Task<Void, Never>?
  private var meter = PlayMeter()
  private var retry = 0.0
  var awaiting: Bool { pending != nil }
  private var queue: [Listen] {
    get {
      (try? JSONDecoder().decode([Listen].self, from: defaults?.data(forKey: identifier) ?? Data()))
        ?? []
    }
    set { defaults?.set(try? JSONEncoder().encode(newValue), forKey: identifier) }
  }
  private var query: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.sirrcartierr.scarrlett.listening",
      kSecAttrAccount as String: identifier,
    ]
  }
  func start(_ p: Player, _ name: String) {
    defaults = p.library.defaults
    identifier = name + "." + (p.library.owner?.uuidString ?? "guest")
    guard defaults?.bool(forKey: identifier + ".enabled") == true else { return }
    var q = query
    var out: CFTypeRef?
    q[kSecReturnData as String] = true
    if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data,
      let saved = try? JSONDecoder().decode(ListenAccount.self, from: data)
    {
      account = saved
      user = saved.name
    } else {
      status = "Keychain unavailable. Reconnect to continue."
    }
  }
  func connect(_ input: ListenAccount) {
    guard !busy, account == nil else { return }
    busy = true
    status = ""
    let draft = pending ?? input
    auth = Task {
      defer { busy = false }
      do {
        var result = draft
        if draft.server.isEmpty {
          result = try await draft.authorize()
          try Task.checkCancellation()
          if result.name.isEmpty {
            pending = result
            var u = URLComponents(string: "https://www.last.fm/api/auth/")!
            u.queryItems = [
              .init(name: "api_key", value: result.key), .init(name: "token", value: result.token),
            ]
            if let url = u.url { NSWorkspace.shared.open(url) }
            status = "Approve in your browser, then finish here."
            return
          }
        } else {
          result.name = try await draft.verify()
        }
        try Task.checkCancellation()
        var q = query
        q[kSecValueData as String] = try JSONEncoder().encode(result)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        SecItemDelete(query as CFDictionary)
        guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else {
          status = "Keychain save failed"
          return
        }
        queue = []
        pending = nil
        account = result
        user = result.name
        defaults?.set(true, forKey: identifier + ".enabled")
      } catch {
        if !Task.isCancelled { status = "Could not verify. Check authorization and retry." }
      }
    }
  }
  func stop() {
    auth?.cancel()
    sender?.cancel()
    live?.cancel()
    auth = nil
    sender = nil
    live = nil
    pending = nil
    account = nil
    user = ""
    status = ""
    meter = PlayMeter()
    busy = false
  }
  func disconnect() {
    stop()
    queue = []
    defaults?.removeObject(forKey: identifier + ".enabled")
    let result = SecItemDelete(query as CFDictionary)
    if result != errSecSuccess && result != errSecItemNotFound {
      status = "Remove the saved entry in Keychain Access."
    }
  }
  func retryNow() { retry = 0 }
  func poll(_ p: Player, _ position: Double, _ playing: Bool) {
    guard let account else { return }
    let now = ProcessInfo.processInfo.systemUptime
    var song = p.info
    song?.duration = p.duration
    let (current, completed) = meter.sample(
      p.listeningID, song, position, playing && p.source != "Preview", now)
    if let current {
      live?.cancel()
      live = Task { try? await account.submit(current, live: true) }
    }
    if let completed { queue.append(completed) }
    guard sender == nil, now >= retry, let first = queue.first else { return }
    sender = Task {
      do {
        try await account.submit(first, live: false)
        guard !Task.isCancelled else { return }
        queue.removeAll { $0.id == first.id }
        status = ""
      } catch {
        guard !Task.isCancelled else { return }
        retry = now + 60
        status = "Listen queued. Retrying in one minute."
      }
      sender = nil
    }
  }
}
