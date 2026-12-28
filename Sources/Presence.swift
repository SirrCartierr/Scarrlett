import Darwin
import SwiftUI

struct PresenceOptions: Codable, Equatable {
  var enabled = false, paused = false, hidden = false, art = true, artLink = false, time = true,
    buttons = true, link1 = true, link2 = false
  var client = "", status = "Line 1", line1 = "Song title", line2 = "Artist", line3 = "Album",
    badge = "None", first = "Song", second = "None"
  var valid: Bool {
    (16...21).contains(client.count) && client.allSatisfy { $0.isASCII && $0.isNumber }
  }
}
struct PresenceCard {
  var song: SongInfo?, track: LikedTrack?, playing: Bool, position: Double, duration: Double
  let options: PresenceOptions
  var artistImage: String?
  @MainActor init(_ p: Player, _ options: PresenceOptions) {
    if options.badge == "Artist photo", let artist = p.current?.artistID {
      artistImage =
        (p.browser.home + p.browser.explore + p.browser.suggestions).first {
          $0.kind == .artist && $0.id == artist
        }?.image
    }
    self.options = options
    song = p.info
    track = p.current
    playing = p.playing
    position = p.time
    duration = p.duration
  }
  func text(_ field: String) -> String {
    guard !options.hidden, let song else { return "" }
    switch field {
    case "Song title", "Song": return song.title
    case "Artist": return song.artist
    case "Album": return song.album
    default: return ""
    }
  }
  func url(_ field: String) -> String? {
    guard !options.hidden, let track, track.source == "YouTube Music" else { return nil }
    let id: String?
    switch field {
    case "Song title", "Song": id = track.uri
    case "Artist": id = track.artistID
    case "Album": id = track.albumID
    default: return nil
    }
    guard let id, !id.isEmpty,
      id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "-" })
    else { return nil }
    return "https://music.youtube.com/"
      + (["Artist", "Album"].contains(field) ? "browse/" : "watch?v=") + id
  }
  var actions: [[String: String]] {
    guard options.buttons else { return [] }
    var result = [[String: String]]()
    for field in [options.first, options.second] {
      if let link = url(field), !result.contains(where: { $0["url"] == link }) {
        result.append([
          "label": field == "Song" ? "Listen on YouTube Music" : "Open " + field, "url": link,
        ])
      }
    }
    return result
  }
  func payload() -> Data? {
    let o = options
    guard o.enabled, song != nil, playing || (o.paused && position > 0) else { return nil }
    var a: [String: Any] = ["type": 2]
    if !o.hidden {
      a["status_display_type"] = o.status == "Line 1" ? 1 : o.status == "Line 2" ? 2 : 0
      for (key, field, linked) in [("details", o.line1, o.link1), ("state", o.line2, o.link2)] {
        let value = text(field)
        if !value.isEmpty {
          a[key] = String(value.prefix(128))
          if linked { a[key + "_url"] = url(field) }
        }
      }
      if o.art, let image = track?.image, let u = URL(string: image), u.scheme == "https",
        let h = u.host,
        h.hasSuffix(".ytimg.com") || h.hasSuffix(".googleusercontent.com")
          || h.hasSuffix(".ggpht.com")
      {
        var assets = ["large_image": image]
        if !text(o.line3).isEmpty { assets["large_text"] = String(text(o.line3).prefix(128)) }
        if o.artLink { assets["large_url"] = url("Album") ?? url("Song") }
        if o.badge == "App icon" { assets["small_image"] = "scarrlett" }
        if let artistImage, let url = URL(string: artistImage), url.scheme == "https",
          let host = url.host,
          host.hasSuffix(".googleusercontent.com") || host.hasSuffix(".ggpht.com")
        {
          assets["small_image"] = artistImage
        }
        a["assets"] = assets
      }
      if o.time && playing && duration > position {
        let start = Int(Date().timeIntervalSince1970 - position)
        a["timestamps"] = ["start": start, "end": start + Int(duration)]
      }
      if !actions.isEmpty { a["buttons"] = actions }
    }
    return try? JSONSerialization.data(withJSONObject: a, options: .sortedKeys)
  }
}

// Keep blocking Discord IPC off the playback and UI threads.
actor DiscordPipe {
  private var socket: FileHandle?, client = ""
  func close() {
    try? socket?.close()
    socket = nil
    client = ""
  }
  private func send(_ op: UInt32, _ data: Data) throws {
    guard let socket else { throw URLError(.cannotConnectToHost) }
    var frame = Data()
    for n in [op, UInt32(data.count)] {
      withUnsafeBytes(of: n.littleEndian) { frame.append(contentsOf: $0) }
    }
    frame.append(data)
    try socket.write(contentsOf: frame)
  }
  private func read(_ count: Int) throws -> Data {
    var bytes = Data()
    while bytes.count < count {
      guard let part = try socket?.read(upToCount: count - bytes.count), !part.isEmpty else {
        throw URLError(.networkConnectionLost)
      }
      bytes.append(part)
    }
    return bytes
  }
  private func receive(_ nonce: String?) throws {
    for _ in 0..<12 {
      let header = try read(8)
      let op = header.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
      let length = header.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self) }
      guard length < 1_048_576, op != 2 else { throw URLError(.cannotParseResponse) }
      let body = try read(Int(length))
      if op == 3 {
        try send(4, body)
        continue
      }
      let value = try JSONSerialization.jsonObject(with: body) as? [String: Any]
      if value?["evt"] as? String == "ERROR" { throw URLError(.badServerResponse) }
      if let nonce {
        if value?["nonce"] as? String == nonce { return }
      } else if value?["evt"] as? String == "READY" {
        return
      }
    }
    throw URLError(.timedOut)
  }
  private func open(_ id: String) throws {
    close()
    for base in [NSTemporaryDirectory(), "/tmp"] {
      for i in 0..<10 {
        let path = URL(fileURLWithPath: base).appendingPathComponent("discord-ipc-" + String(i))
          .path
        var st = stat()
        guard lstat(path, &st) == 0, st.st_uid == getuid(), (st.st_mode & S_IFMT) == S_IFSOCK else {
          continue
        }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        guard path.utf8.count < MemoryLayout.size(ofValue: addr.sun_path) else { continue }
        withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: path.utf8) }
        let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { continue }
        var timeout = timeval(tv_sec: 2, tv_usec: 0)
        var one: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, 4)
        for opt in [SO_RCVTIMEO, SO_SNDTIMEO] {
          setsockopt(fd, SOL_SOCKET, opt, &timeout, socklen_t(MemoryLayout<timeval>.size))
        }
        let ok = withUnsafePointer(to: &addr) { ptr in
          ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) {
            Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
          }
        }
        guard ok == 0 else {
          Darwin.close(fd)
          continue
        }
        socket = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        try send(0, JSONSerialization.data(withJSONObject: ["v": 1, "client_id": id]))
        try receive(nil)
        client = id
        return
      }
    }
    throw URLError(.cannotConnectToHost)
  }
  func update(_ id: String, _ payload: Data?) -> Bool {
    do {
      if socket == nil || client != id { try open(id) }
      let nonce = UUID().uuidString
      let activity: Any = try payload.map { try JSONSerialization.jsonObject(with: $0) } ?? NSNull()
      let args: [String: Any] = ["pid": getpid(), "activity": activity]
      try send(
        1,
        JSONSerialization.data(withJSONObject: [
          "cmd": "SET_ACTIVITY", "args": args, "nonce": nonce,
        ]))
      try receive(nonce)
      return true
    } catch {
      close()
      return false
    }
  }
}
