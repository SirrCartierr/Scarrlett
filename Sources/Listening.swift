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

final class NoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) { completionHandler(nil) }
}

struct ListenAccount: Codable, Sendable {
  var session: Bool?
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
  private func request(_ url: String, body: Data? = nil) async throws
    -> [String: Any]
  {
    guard let address = URL(string: url) else { throw URLError(.badURL) }
    var r = URLRequest(
      url: address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
    r.setValue(
      "Scarrlett/1.5.5 (https://github.com/SirrCartierr/Scarrlett)",
      forHTTPHeaderField: "User-Agent")
    r.httpShouldHandleCookies = false
    r.setValue("Token " + token, forHTTPHeaderField: "Authorization")
    if let body {
      r.httpMethod = "POST"
      r.httpBody = body
      r.setValue(
        "application/json",
        forHTTPHeaderField: "Content-Type")
    }
    try Task.checkCancellation()
    let (data, res) = try await URLSession.shared.data(for: r, delegate: NoRedirect())
    guard let h = res as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    guard (200..<300).contains(h.statusCode) else {
      let message =
        (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["error"] as? String
      let allowed = [
        "Invalid authorization token.", "You need to provide an Authorization header.",
        "Insufficient scope.", "Provided Authorization header is invalid.", "Invalid access token.",
      ]
      let detail = message?.lowercased() ?? ""
      let hint: String
      if detail.contains("email") || detail.contains("e-mail") {
        hint = "Verify your email in MetaBrainz, then sign in to ListenBrainz again."
      } else if detail.contains("paus") {
        hint = "ListenBrainz has paused incoming listens. Resume them in your account settings."
      } else {
        hint = allowed.first(where: { $0 == message }) ?? "Server rejected the request."
      }
      throw NSError(
        domain: "Scarrlett.HTTP", code: h.statusCode,
        userInfo: ["reason": hint])
    }
    guard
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
  func submit(_ item: Listen, live: Bool) async throws {
    let s = item.song
    var metadata: [String: Any] = [
      "artist_name": s.artist, "track_name": s.title,
      "additional_info": [
        "media_player": "Scarrlett", "submission_client": "Scarrlett",
        "submission_client_version": "1.5.5",
      ],
    ]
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

@MainActor @Observable final class ListeningService {
  var status = ""
  var user = ""
  var busy = false
  var pair: ConnectionPair?
  private(set) var account: ListenAccount?
  func restorePair(_ saved: ListenAccount?) {
    pendingRestore = false
    needsUnlock = false
    account = saved
    user = saved?.name ?? ""
    status = ""
  }
  private func persist(_ value: ListenAccount) throws -> Bool {
    if let pair, pair.enabled {
      guard var record = pair.record else { return false }
      record.brainz = value
      return pair.write(record)
    }
    let changes = [kSecValueData as String:try JSONEncoder().encode(value)]
    let result = SecItemUpdate(query as CFDictionary,changes as CFDictionary)
    if result != errSecItemNotFound { return result == errSecSuccess }
    var entry = query
    entry[kSecValueData as String] = changes[kSecValueData as String]
    entry[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    return SecItemAdd(entry as CFDictionary,nil) == errSecSuccess
  }
  private var defaults: UserDefaults?
  private var identifier = ""
  private var auth: Task<Void, Never>?
  private var sender: Task<Void, Never>?
  private var live: Task<Void, Never>?
  private var meter = PlayMeter()
  private var retry = 0.0
  private var queue: [Listen] {
    get {
      (try? JSONDecoder().decode([Listen].self, from: defaults?.data(forKey: identifier) ?? Data()))
        ?? []
    }
    set { defaults?.set(try? JSONEncoder().encode(newValue), forKey: identifier) }
  }
  var query: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.sirrcartierr.scarrlett.listening",
      kSecAttrAccount as String: identifier,
    ]
  }
  private var pendingRestore = false
  func start(_ p: Player, _ name: String) {
    defaults = p.library.defaults
    identifier = name + "." + (p.library.owner?.uuidString ?? "guest")
    if let pair, pair.enabled { restorePair(pair.record?.brainz); return }
    pendingRestore = defaults?.bool(forKey: identifier + ".enabled") == true
    if pendingRestore && !queue.isEmpty { restoreIfNeeded() }
  }
  private(set) var needsUnlock = false
  func restoreIfNeeded(interactive: Bool = false) {
    guard pendingRestore || (interactive && needsUnlock) else { return }
    pendingRestore = false
    var q = query
    var out: CFTypeRef?
    q[kSecReturnData as String] = true
    let result = SavedAccess.read(q, &out, interactive: interactive)
    needsUnlock = result != errSecSuccess && result != errSecItemNotFound
    if needsUnlock { status = "Unlock to resume sharing listens."; return }
    status = ""
    if result == errSecSuccess, let data = out as? Data,
      let saved = try? JSONDecoder().decode(ListenAccount.self, from: data)
    {
      account = saved
      user = saved.name
    } else {
      status = "Keychain unavailable. Reconnect to continue."
    }
  }
  var browserLogin: Bool { account?.session != nil }
  var canRefresh: Bool { account?.server == "https://api.listenbrainz.org" }
  func renew(_ value: String? = nil) {
    guard var replacement = account, canRefresh, !busy else { return }
    replacement.session = nil
    if let value { replacement.token = value.trimmingCharacters(in: .whitespacesAndNewlines) }
    busy = true
    auth = Task {
      defer { busy = false }
      do {
        let verified: String
        if value == nil {
          let grant = try await Grant.login(spotify: false)
          verified = try await grant.identity()
          replacement.session = true
          replacement.token = grant.access
        } else {
          verified = try await replacement.verify()
        }
        try Task.checkCancellation()
        guard verified == user else {
          status = "Different account. Disconnect first."
          return
        }
        guard try persist(replacement) else {
          status = "Keychain update failed"
          return
        }
        account = replacement
        retry = 0
        status = "Token verified"
      } catch { if !Task.isCancelled { status = "Token verification failed" } }
    }
  }
  func connect(_ input: ListenAccount, login: (@MainActor () async throws -> Grant)? = nil) {
    guard !busy, account == nil else { return }
    busy = true
    status = ""
    auth = Task {
      defer { busy = false }
      do {

        var result = input
        if let login {
          let grant = try await login()
          result.session = true
          result.token = grant.access
          result.name = try await grant.identity()
        } else {
          result.name = try await input.verify()
        }
        try Task.checkCancellation()
        guard try persist(result) else {
          status = "Keychain save failed"
          return
        }
        queue = []

        account = result
        user = result.name
        defaults?.set(true, forKey: identifier + ".enabled")
      } catch {
        if !Task.isCancelled { status = "Could not verify. Check authorization and retry." }
      }
    }
  }
  func stop() {
    needsUnlock = false
    pendingRestore = false
    auth?.cancel()
    sender?.cancel()
    live?.cancel()
    auth = nil
    sender = nil
    live = nil

    account = nil
    user = ""
    status = ""
    offline=false
    meter = PlayMeter()
    busy = false
  }
  func disconnect() {
    if let pair, var record = pair.record {
      record.brainz = nil
      guard pair.write(record) else { return }
    }
    stop()
    queue = []
    defaults?.removeObject(forKey: identifier + ".enabled")
    if pair?.enabled == true { return }
    let result = SecItemDelete(query as CFDictionary)
    if result != errSecSuccess && result != errSecItemNotFound {
      status = "Remove the saved entry in Keychain Access."
    }
  }
  private static func reason(_ error: Error) -> String {
    let e = error as NSError
    return (e.domain == "Scarrlett.HTTP" ? "HTTP " : "Network ") + String(e.code) + " "
      + (e.userInfo["reason"] as? String ?? "")
  }
  var offline=false {
    didSet {
      if offline {live?.cancel()}
      else {
        retry=0
        if queue.isEmpty {status=""}
      }
    }
  }
  func retryNow() { retry = 0 }
  func poll(_ p: Player, _ position: Double, _ playing: Bool) {
    if playing && p.source != "Preview" { restoreIfNeeded() }
    guard let account else { return }
    let now = ProcessInfo.processInfo.systemUptime
    var song = p.info
    song?.duration = p.duration
    let (current, completed) = meter.sample(
      p.listeningID, song, position, playing && p.source != "Preview", now)
    if offline {
      if let completed {queue.append(completed)}
      status=queue.isEmpty ? "Offline · holding new listens":"Listen queued · offline"
      return
    }
    if let current {
      live?.cancel()
      live = Task {
        do {
          try await account.submit(current, live: true)
          if !Task.isCancelled && queue.isEmpty { status = "Now Playing accepted" }
        } catch {
          if !Task.isCancelled && queue.isEmpty {
            status = "Now Playing failed · " + Self.reason(error)
          }
        }
      }
    }
    if let completed { queue.append(completed) }
    guard !busy, sender == nil, now >= retry, let first = queue.first else { return }
    sender = Task {
      do {
        try await account.submit(first, live: false)
        guard !Task.isCancelled else { return }
        queue.removeAll { $0.id == first.id }
        status = "Listen accepted"
      } catch {
        guard !Task.isCancelled else { return }
        retry = now + 60
        status = "Listen queued · " + Self.reason(error) + " · Retrying in one minute"
      }
      sender = nil
    }
  }
}
