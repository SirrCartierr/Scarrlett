@preconcurrency import MusicKit
import SwiftUI
import WebKit

@MainActor @Observable final class Library {
  var songs: [Song] = []
  var playlists: [Playlist] = []
  var message = ""
  var connected = false
  var busy = false
  var player: ApplicationMusicPlayer { .shared }

  func connect() async {
    guard !busy else { return }
    guard Bundle.main.object(forInfoDictionaryKey: "NSAppleMusicUsageDescription") != nil else {
      message = "Apple Music needs the configured app bundle. See the setup in README."
      return
    }
    busy = true
    defer { busy = false }
    guard await MusicAuthorization.request() == .authorized else {
      message = "Allow Music access in System Settings → Privacy & Security."
      return
    }
    do {
      let sub = try await MusicSubscription.current
      guard sub.canPlayCatalogContent else {
        message = "An Apple Music subscription is required."
        return
      }
      songs = Array(try await MusicLibraryRequest<Song>().response().items)
      playlists = Array(try await MusicLibraryRequest<Playlist>().response().items)
      connected = true
      message = songs.isEmpty && playlists.isEmpty ? "Your library is empty." : ""
    } catch { message = error.localizedDescription }
  }

  func play(_ song: Song? = nil, playlist: Playlist? = nil) async {
    do {
      if let song { player.queue = .init(for: songs, startingAt: song) }
      if let playlist { player.queue = [playlist] }
      try await player.play()
      message = ""
    } catch { message = error.localizedDescription }
  }
}

struct MusicPane: View {
  let library: Library
  @ObservedObject var state: MusicPlayer.State
  @ObservedObject var queue: ApplicationMusicPlayer.Queue
  @State private var filter = ""
  var body: some View {
    VStack(spacing: 16) {
      if library.connected {
        TextField("Search", text: $filter).textFieldStyle(.roundedBorder)
        List {
          ForEach(
            library.playlists.filter {
              filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter)
            }
          ) { list in
            Button {
              Task { await library.play(playlist: list) }
            } label: {
              Label(list.name, systemImage: "music.note.list")
            }
          }
          ForEach(
            library.songs.filter {
              filter.isEmpty || ($0.title + $0.artistName).localizedCaseInsensitiveContains(filter)
            }
          ) { song in
            Button(song.title + "   ·   " + song.artistName) { Task { await library.play(song) } }
          }
        }.scrollContentBackground(.hidden).buttonStyle(.plain)
        if let item = queue.currentEntry {
          HStack(spacing: 22) {
            Text(item.title).lineLimit(1)
            Button("Previous", systemImage: "backward.fill") {
              Task {
                do { try await library.player.skipToPreviousEntry() } catch {
                  library.message = error.localizedDescription
                }
              }
            }
            if state.playbackStatus == .playing {
              Button("Pause", systemImage: "pause.fill") { library.player.pause() }
            } else {
              Button("Play", systemImage: "play.fill") { Task { await library.play() } }
            }
            Button("Next", systemImage: "forward.fill") {
              Task {
                do { try await library.player.skipToNextEntry() } catch {
                  library.message = error.localizedDescription
                }
              }
            }
          }.labelStyle(.iconOnly).buttonStyle(.plain).padding(20).glassEffect()
        }
      } else if library.busy {
        ProgressView()
      } else {
        Text("Apple Music").font(.system(size: 42, design: .serif))
        Button("Connect") { Task { await library.connect() } }.buttonStyle(.glass)
      }
      if !library.message.isEmpty { Text(library.message).foregroundStyle(.secondary) }
    }.task {
      if !library.connected && MusicAuthorization.currentStatus == .authorized {
        await library.connect()
      }
    }
  }
}

struct VideoPane: View {
  @State private var link = ""
  @State private var embed: URL?
  @State private var invalid = false

  static func playerURL(_ input: String) -> URL? {
    guard let url = URLComponents(string: input.trimmingCharacters(in: .whitespacesAndNewlines)),
      let host = url.host?.lowercased(),
      ["youtube.com", "www.youtube.com", "music.youtube.com", "m.youtube.com", "youtu.be"].contains(
        host)
    else { return nil }
    let video =
      host == "youtu.be"
      ? url.path.split(separator: "/").first.map(String.init)
      : url.queryItems?.first(where: { $0.name == "v" })?.value
    let list = url.queryItems?.first(where: { $0.name == "list" })?.value
    let base = "https://www.youtube.com/embed/"
    if let video, video.wholeMatch(of: /[A-Za-z0-9_-]{11}/) != nil {
      return URL(string: base + video)
    }
    if let list, list.wholeMatch(of: /[A-Za-z0-9_-]{2,120}/) != nil {
      return URL(string: base + "videoseries?list=" + list)
    }
    return nil
  }
  func load() {
    embed = Self.playerURL(link)
    invalid = embed == nil
  }
  var body: some View {
    VStack(spacing: 16) {
      if embed == nil { Text("YouTube").font(.system(size: 42, design: .serif)) }
      HStack {
        TextField("Video or playlist URL", text: $link).onSubmit(load)
        Button("Load", action: load).buttonStyle(.glass)
      }.frame(maxWidth: 560)
      if invalid { Text("Invalid link") }
      if let embed { VideoFrame(url: embed).id(embed).frame(minWidth: 400, minHeight: 225) }
    }
  }
}

struct VideoFrame: NSViewRepresentable {
  let url: URL
  func makeNSView(context: Context) -> WKWebView {
    let view = WKWebView()
    var request = URLRequest(url: url)
    let identifier = Bundle.main.bundleIdentifier ?? "com.sirrcartierr.scarrlett"
    request.setValue("https://" + identifier.lowercased() + "/", forHTTPHeaderField: "Referer")
    view.load(request)
    return view
  }
  func updateNSView(_ view: WKWebView, context: Context) {}
  static func dismantleNSView(_ view: WKWebView, coordinator: ()) {
    view.stopLoading()
    view.loadHTMLString("", baseURL: nil)
  }
}
