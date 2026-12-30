import SwiftUI
import UniformTypeIdentifiers

struct PlaylistLink: Equatable, Sendable {
  let id: String
  var url: URL { URL(string: "https://open.spotify.com/playlist/" + id)! }
  init?(_ text: String) {
    let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard raw.utf8.count < 4096 else { return nil }
    let candidate: String
    if raw.hasPrefix("spotify:playlist:") {
      candidate = String(raw.dropFirst("spotify:playlist:".count))
    } else {
      guard let c = URLComponents(string: raw), c.scheme?.lowercased() == "https",
        c.host?.lowercased() == "open.spotify.com", c.user == nil, c.password == nil, c.port == nil
      else { return nil }
      var parts = c.percentEncodedPath.split(separator: "/").map(String.init)
      if parts.count == 3, parts[0].wholeMatch(of: /intl-[a-zA-Z]{2}(-[a-zA-Z]{2})?/) != nil {
        parts.removeFirst()
      }
      guard parts.count == 2, parts[0] == "playlist" else { return nil }
      candidate = parts[1]
    }
    guard candidate.wholeMatch(of: /[a-zA-Z0-9]{22}/) != nil else { return nil }
    id = candidate
  }
}
struct PlaylistPreview {
  let link: PlaylistLink
  let name: String
  let count: Int?
  let image: URL?
  var list: TransferList { TransferList(id: link.id, name: name) }
}
enum PlaylistProblem: LocalizedError {
  case ownership, empty
  var errorDescription: String? {
    switch self {
    case .ownership: return "Editorial and other people’s playlists are unsupported. Choose your own playlist or import JSON or CSV."
    case .empty: return "This playlist has no supported tracks."
    }
  }
}
extension PlaylistBridge {
  func lookup(_ link: PlaylistLink) async throws -> PlaylistPreview {
    let profile = try await api("me")
    let info = try await api("playlists/" + link.id)
    return try Self.preview(link, profile, info)
  }
  static func preview(_ link: PlaylistLink, _ profile: ServiceJSON, _ info: ServiceJSON) throws
    -> PlaylistPreview
  {
    guard let me = profile["id"] as? String, !me.isEmpty, let owner = info["owner"] as? ServiceJSON,
      owner["id"] as? String == me, info["id"] as? String == link.id
    else { throw PlaylistProblem.ownership }
    let image = (info["images"] as? [ServiceJSON])?.first?["url"] as? String
    let art = image.flatMap { URL(string: $0) }.flatMap { url -> URL? in
      guard url.scheme == "https", let host = url.host,
        host.hasSuffix(".scdn.co") || host.hasSuffix(".spotifycdn.com"), url.user == nil,
        url.password == nil
      else { return nil }
      return url
    }
    let container = (info["items"] ?? info["tracks"]) as? ServiceJSON
    let title = info["name"] as? String ?? ""
    return PlaylistPreview(
      link: link, name: title.isEmpty ? "Spotify playlist" : title,
      count: container?["total"] as? Int, image: art)
  }
  func fetch(_ list: TransferList) async throws -> TransferList {
    let items = try await pages("playlists/" + list.id + "/items")
    let songs = items.compactMap { entry -> SongInfo? in
      guard let t = (entry["item"] ?? entry["track"]) as? ServiceJSON,
        (t["type"] as? String ?? "track") == "track"
      else { return nil }
      return Self.song(t)
    }
    guard !songs.isEmpty else { throw PlaylistProblem.empty }
    return TransferList(
      omitted: items.count - songs.count, id: list.id, name: list.name, tracks: songs)
  }
  func findLink() {
    guard !busy, !migration.busy, migration.review.isEmpty, let link = PlaylistLink(linkText),
      grant != nil
    else { return }
    preview = nil
    perform { [self] in
      do {
        let found = try await lookup(link)
        if link == PlaylistLink(linkText) { preview = found }
      } catch let error as PlaylistProblem { message = error.localizedDescription } catch let error
        as NSError where error.code == 404
      { message = "Playlist unavailable. Check the link and connected account." }
    }
  }
}
struct LinkPanel: View {
  @Bindable var model: PlaylistBridge
  let p: Player
  @State private var targeting = false
  private var valid: PlaylistLink? { PlaylistLink(model.linkText) }
  var body: some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack {
        Label("Playlist link", systemImage: "link").font(.headline)
        Spacer()
        Button("Paste") {
          guard let text = NSPasteboard.general.string(forType: .string),
            let pasted = PlaylistLink(text)
          else {
            model.message = "Use a full playlist link or import JSON or CSV. Short links are unsupported."
            return
          }
          model.message = ""
          model.linkText = pasted.url.absoluteString
        }
      }
      TextField("Paste or drop a Spotify playlist link", text: $model.linkText)
        .onSubmit { model.findLink() }
        .onChange(of: model.linkText) { _, _ in
          model.preview = nil
          model.message = ""
        }
        .accessibilityLabel("Spotify playlist URL")
      if (!model.linkText.isEmpty || !model.message.isEmpty) && !model.migration.busy && model.migration.review.isEmpty {
        Button("Import JSON or CSV instead") { model.migration.choose() }.disabled(model.busy)
      }
      if valid == nil && !model.linkText.isEmpty {
        Text(
          "Copy a playlist link from Spotify’s Share menu. Song, album and shortened links aren’t supported."
        ).font(.caption).foregroundStyle(.secondary)
      } else if model.grant == nil {
        Text(
          "Connect Spotify above to use a link to your own playlist. File imports work for everyone."
        ).font(.callout).foregroundStyle(.secondary)
      } else if let found = model.preview, found.link == valid {
        HStack(spacing: 12) {
          if let url = found.image {
            AsyncImage(url: url) { image in
              image.resizable().scaledToFit()
            } placeholder: {
              Image(systemName: "music.note.list")
            }.frame(width: 58, height: 58)
          }
          VStack(alignment: .leading, spacing: 4) {
            Text(found.name).font(.headline).lineLimit(2)
            if let count = found.count {
              Text("\(count) items").font(.caption).foregroundStyle(.secondary)
            }
            Link("Open in Spotify", destination: found.link.url).buttonStyle(.plain)
              .foregroundStyle(.tint)
          }
        }
        Text(
          "Matching sends titles and artists to YouTube Music. Review results before saving."
        ).font(.caption).foregroundStyle(.secondary)
        Button("Find matches") {
          model.perform { try await model.transfer(found.list, export: false, p: p) }
        }
      } else {
        Button("Find playlist") { model.findLink() }.disabled(valid == nil)
      }
    }.fixedSize(horizontal: false, vertical: true).padding(13).background(
      Color(rgb: p.accent).opacity(targeting ? 0.19 : 0.06), in: .rect(cornerRadius: 15)
    )
    .overlay {
      RoundedRectangle(cornerRadius: 15).strokeBorder(
        Color(rgb: p.accent).opacity(targeting ? 0.9 : 0.24)
      ).allowsHitTesting(false)
    }
    .dropDestination(for: URL.self) { urls, _ in
      guard !model.busy, !model.migration.busy, let first = urls.first else { return false }
      guard let link = PlaylistLink(first.absoluteString) else { return false }
      model.linkText = link.url.absoluteString
      return true
    } isTargeted: {
      targeting = $0
    }
  }
}
