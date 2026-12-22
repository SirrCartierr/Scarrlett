import CoreAudio
import SwiftUI

struct Scrubber: View {
  let value: Double
  let total: Double
  let label: String
  let commit: (Double) -> Void
  @State private var preview: Double?
  @State private var hover = false
  var body: some View {
    GeometryReader { geo in
      let w = max(1, geo.size.width)
      let fraction = min(1, max(0, (preview ?? value) / max(total, 0.001)))
      ZStack(alignment: .leading) {
        Capsule().fill(.white.opacity(0.21))
        Capsule().fill(.white.opacity(0.96)).frame(width: w * fraction)
        if hover || preview != nil {
          Circle().fill(.white).frame(width: 11, height: 11).offset(x: fraction * (w - 11))
        }
      }.frame(height: hover ? 5 : (label == "Position" ? 2 : 5)).frame(height: 28).contentShape(
        Rectangle()
      )
      .onHover { hover = $0 }
      .gesture(
        DragGesture(minimumDistance: 0).onChanged { v in
          preview = total * min(1, max(0, v.location.x / w))
        }.onEnded { v in
          preview = nil
          commit(total * min(1, max(0, v.location.x / w)))
        })
    }.frame(height: 28).accessibilityElement().accessibilityLabel(label)
      .accessibilityValue("\(Int(value)) of \(Int(total))")
      .accessibilityAdjustableAction { dir in
        commit(max(0, min(total, value + (dir == .increment ? 5 : -5))))
      }
  }
}

struct Transport: View {
  let p: Player
  var mini = false
  @State private var loading=false

  var body: some View {
    HStack(spacing: mini ? 14 : 18) {
      if !mini {
        Button("Shuffle", systemImage: "shuffle") { p.control(.shuffle(!p.shuffle)) }
          .disabled(p.source == "Preview").frame(width: 24).opacity(p.shuffle ? 1 : 0.8).help(
            "Shuffle"
          ).background {
            if p.shuffle { Circle().fill(.white.opacity(0.19)).frame(width: 32, height: 32) }
          }
      }
      Button("Previous", systemImage: p.source == "Preview" ? "gobackward.5" : "backward.end") {
        if p.source == "Preview" { p.seek(p.time - 5) } else { p.control(.previous) }
      }.help(p.source == "Preview" ? "Back 5 seconds" : "Previous track")
      Button {
        p.control(.toggle)
      } label: {
        Group {
          if p.connecting && loading {
            ProgressView().controlSize(.small).environment(\.colorScheme,.light)
          } else {
            Image(systemName: p.playing || p.connecting ? "pause.fill" : "play.fill")
          }
        }.font(
          .system(size: mini ? 15 : 20, weight: .bold)
        )
        .contentTransition(.symbolEffect(.replace)).foregroundStyle(.black.opacity(0.9))
        .frame(width: mini ? 34 : 46, height: mini ? 34 : 46).background(.white, in: Circle())
      }.task(id:p.connecting ? p.selectionID:nil) {
        loading=false
        if p.connecting {
          try? await Task.sleep(for:.milliseconds(190))
          if !Task.isCancelled { loading=true }
        }
      }.keyboardShortcut(.space, modifiers: []).accessibilityLabel(p.connecting ? "Pause loading track" : p.playing ? "Pause" : "Play")
      Button("Next", systemImage: p.source == "Preview" ? "goforward.5" : "forward.end") {
        if p.source == "Preview" { p.seek(p.time + 5) } else { p.control(.next) }
      }.help(p.source == "Preview" ? "Forward 5 seconds" : "Next track")
        .disabled(p.streaming && p.nextTrack == nil && !p.loop && !p.autoplay)
        .disabled(p.source == "Local" && !p.loop && !p.shuffle && p.index + 1 >= p.tracks.count)
      if !mini {
        Button("Repeat", systemImage: p.repeatOne ? "repeat.1" : "repeat") { p.cycleRepeat() }
          .help(p.repeatOne ? "Repeat One" : p.loop ? "Repeat All" : "Repeat Off")
          .accessibilityValue(p.repeatOne ? "One" : p.loop ? "All" : "Off")
          .frame(width: 24).opacity(p.loop ? 1 : 0.8).background {
            if p.loop { Circle().fill(.white.opacity(0.19)).frame(width: 32, height: 32) }
          }
      }
    }.buttonStyle(.plain).labelStyle(.iconOnly).font(
      .system(size: mini ? 14 : 16, weight: .semibold))
  }
}

struct Options: View {
  let editLyrics:()->Void
  @Bindable var p: Player
  @AppStorage("look") var look = Look.original
  @AppStorage("brightness") var brightness = 0.78
  @AppStorage("motion") var motion = true
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Appearance").font(.headline)
      Picker("Style", selection: $look) {
        ForEach(Look.allCases, id: \.self) { Text($0 == .soft ? "Soft" : $0.rawValue) }
      }
      Slider(value: $brightness, in: 0.3...1) { Text("Brightness") }
      Toggle("Animate waves and album colours", isOn: $motion)
      Divider()
      Text("Lyrics").font(.headline)
      LyricsStyleButton(open:editLyrics)
      Toggle("YouTube Music and LRCLIB", isOn: $p.online)
      Toggle("Also search Unison", isOn: $p.unison).disabled(!p.online)
      Toggle("Better Lyrics",isOn:$p.betterLyrics).disabled(!p.online)
      Toggle("Local ytm-rs lyrics",isOn:$p.localLyrics)
        .help("Read matching lyrics on this Mac by recording ID. No local files are uploaded.")
      Text("Enabled online services receive song details for this track and upcoming songs. Unison also receives the video ID.").font(.caption)
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      if p.info != nil {
        HStack {
          Stepper(
            "Timing  \(p.offset, specifier:"%+.1f") s", onIncrement: { p.adjust(p.offset + 0.1) },
            onDecrement: { p.adjust(p.offset - 0.1) })
          Button("Reset") { p.adjust(0) }
        }.monospacedDigit()
        if p.source != "Preview" { Button("Import LRC or TTML…", action: p.importLyrics) }
      }
    }.toggleStyle(.switch).controlSize(.small).padding(20).frame(width: 300)
  }
}

struct LyricFooter: View {
  let p: Player
  @State private var finder = false
  var body: some View {
    HStack(spacing: 10) {
      if let url = p.sheet.sourceURL {
        Link(p.sheet.credit, destination: url)
        if let profile = p.sheet.authorURL {
          Link("Submitted by " + p.sheet.author, destination: profile)
        }
      } else {
        Text(p.sheet.credit)
      }
      if p.sheet.quality > 0 {
        Text("·")
        Text(p.sheet.timingLabel)
      }
      if p.streaming && (p.online || p.pinnedLyrics) {
        if p.alternatives.count > 1 && !p.pinnedLyrics {
          Menu("Source") {
            ForEach(p.alternatives.indices, id: \.self) { i in
              let option = p.alternatives[i]
              Button(option.credit + " · " + option.timingLabel) { p.rememberLyrics(option) }
            }
          }.fixedSize()
        }
        if p.pinnedLyrics {
          Button("Use automatic",action:p.search).buttonStyle(.glass).controlSize(.small)
        } else {
          Button("Refresh lyrics",systemImage:"arrow.clockwise",action:p.search)
            .labelStyle(.iconOnly).buttonStyle(.glass).controlSize(.small)
            .disabled(p.findingLyrics).help("Refresh lyrics")
        }
        if p.online {Button("Find lyrics", systemImage: "magnifyingglass") { finder = true }
          .buttonStyle(.glass).controlSize(.small)
          .sheet(isPresented: $finder) {
            if let song = p.info { LyricFinder(p:p,song:song).id(p.selectionID) }
          }}
      }
    }.font(.caption.weight(.medium)).foregroundStyle(.secondary).tint(.white).lineLimit(1)
  }
}

struct LyricFinder: View {
  let p: Player
  let song: SongInfo
  @Environment(\.dismiss) var dismiss
  @State private var title = ""
  @State private var artist = ""
  @State private var items = [Recording]()
  @State private var message = ""
  @State private var job: Task<Void, Never>?
  func run() {
    job?.cancel()
    items = []
    message = "Searching…"
    job = Task {
      do {
        let query=SongInfo(title:title,artist:artist,album:song.album,duration:song.duration)
        let result=try await Catalog.matches(query,manual:true)
        guard !Task.isCancelled else { return }
        items = result.filter { $0.sheet.valid(for:song) }.sorted {
          abs(($0.duration ?? 0) - song.duration) < abs(($1.duration ?? 0) - song.duration)
        }
        message = items.isEmpty ? "No results. Try a shorter title or leave the artist blank." : ""
      } catch { if !Task.isCancelled { message = "Couldn’t reach LRCLIB. Try again." } }
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("Find lyrics").font(.title2.bold())
        Spacer()
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      Text("LRCLIB · Choose the same recording and version. Your choice is saved for this song.")
        .foregroundStyle(.secondary)
      HStack {
        TextField("Song title", text: $title)
        TextField("Artist", text: $artist)
        Button("Search", action: run).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
          .keyboardShortcut(.defaultAction)
      }
      if !message.isEmpty { Text(message) }
      ScrollView {
        LazyVStack(alignment: .leading) {
          ForEach(items) { item in
            Button {
              if p.info==song {
                var match=item.sheet
                match.approximate=item.score(for:song)==nil || abs((item.duration ?? 0)-song.duration)>3.5
                p.rememberLyrics(match)
              }
              dismiss()
            } label: {
              HStack {
                VStack(alignment: .leading) {
                  Text(item.trackName).bold()
                  Text(item.artistName + " · " + (item.albumName ?? "")).foregroundStyle(.secondary)
                }
                Spacer()
                Text(item.score(for:song) == nil ? "Check version":item.sheet.timingLabel)
                Text("\(Int(item.duration ?? 0))s").monospacedDigit()
              }.lineLimit(1).padding(10).background(
                .white.opacity(0.06), in: .rect(cornerRadius: 12))
            }.buttonStyle(.plain)
          }
        }
      }
    }.padding(24).frame(width: 580, height: 420)
      .onAppear {
        title = song.bareTitle
        artist = song.lead
        run()
      }.onDisappear { job?.cancel() }
  }
}

struct TrackActions: View {
  let p: Player
  let song: SongInfo
  let compact: Bool
  private var rating: Int { p.rating }
  let art:Namespace.ID
  let open:()->Void
  @State private var hover = false
  @Environment(\.accessibilityReduceMotion) var reduced
  var body: some View {
    HStack(spacing: 10) {
      Button(action:open) {
        HStack(spacing: 10) {
          Sleeve(p: p).frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 8))
            .overlay {
              if hover {
                Image(systemName:"arrow.up.left.and.arrow.down.right")
                  .font(.system(size:14,weight:.bold)).frame(width:52,height:52)
                  .background(.black.opacity(0.35),in:.rect(cornerRadius:8))
              }
            }.scaleEffect(hover && !reduced ? 1.05 : 1)
            .background {
              if !p.browser.now && !reduced {
                Sleeve(p:p).matchedGeometryEffect(id:"cover",in:art).frame(width:52,height:52).clipShape(.rect(cornerRadius:8))
              }
            }
          VStack(alignment: .leading, spacing: 3) {
            Text(song.title).font(.system(size: 14, weight: .semibold))
            Text(
              compact
                ? song.artist
                : [song.artist, song.album].filter { !$0.isEmpty }.joined(separator: " • ")
            )
            .foregroundStyle(.secondary).font(.system(size: 12))
          }.lineLimit(1).frame(minWidth: 48, maxWidth: .infinity, alignment: .leading)
        }.contentShape(Rectangle())
      }.help("Show Now Playing").accessibilityLabel("Show Now Playing, " + song.title + " by " + song.artist)
        .background(.white.opacity(hover ? 0.07:0),in:.rect(cornerRadius:10))
        .onHover { over in
          if over && !hover { NSCursor.pointingHand.push() }
          if !over && hover { NSCursor.pop() }
          hover = over
        }
        .onDisappear { if hover { NSCursor.pop(); hover = false } }
        .animation(reduced ? nil:.easeOut(duration:0.16),value:hover)
      Button {
        p.rate(rating == 1 ? 0 : 1)
      } label: {
        Image(systemName: rating == 1 ? "heart.fill" : "heart").foregroundStyle(
          rating == 1 ? Color.pink : .white)
      }.help("Like in Scarrlett").accessibilityLabel("Like in Scarrlett").accessibilityValue(
        rating == 1 ? "On" : "Off")
      if !compact {
        Button {
          p.rate(rating == -1 ? 0 : -1)
        } label: {
          Image(systemName: rating == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
        }.help("Dislike in Scarrlett").accessibilityLabel("Dislike in Scarrlett")
          .accessibilityValue(
            rating == -1 ? "On" : "Off")
      }
      Menu {
        if compact {
          Button(
            rating == -1 ? "Undo dislike" : "Dislike in Scarrlett", systemImage: "hand.thumbsdown"
          ) { p.rate(rating == -1 ? 0 : -1) }
        }
        if let current=p.current {PlaylistAction(player:p,track:current)}
        Button("Copy title and artist") {
          let board = NSPasteboard.general
          board.clearContents()
          board.setString(song.title + " — " + song.artist, forType: .string)
        }
        Button("Restart track") { p.seek(0) }.disabled(p.duration <= 0)
        Button("Stop",action:p.stop)
        if p.source != "Preview" { Button("Import lyrics…", action: p.importLyrics) }
        Divider()
        Text(p.library.owner==nil ? "Ratings are saved on this Mac":"Ratings sync with your Scarrlett account")
      } label: {
        Image(systemName: "ellipsis").rotationEffect(.degrees(90)).frame(width: 18, height: 26)
      }
      .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Track options")
    }.buttonStyle(.plain).font(.system(size: 17))
  }
}

struct PlayBar: View {
  let p: Player
  @Binding var lyrics: Bool
  @Binding var focus: Bool
  @Binding var queue: Bool
  let art:Namespace.ID
  let open:()->Void
  @State private var showVolume = false
  @State private var outputs = false

  @State private var beforeMute = [String: Int]()
  @AppStorage("showRemaining") var remaining = false
  @Environment(\.openWindow) var openWindow
  @Environment(\.accessibilityReduceMotion) var reduce
  func stamp(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
  var clock: some View {
    Button {
      remaining.toggle()
    } label: {
      Text(
        (remaining ? "−" + stamp(max(0, p.duration - p.time)) : stamp(p.time)) + " / "
          + stamp(p.duration)
      )
      .font(.system(size: 12, weight: .medium)).monospacedDigit().fixedSize()
    }.help("Toggle elapsed or remaining time")
  }
  var volume: some View {
    HStack(spacing: 6) {
      Button {
        if p.volume > 0 {
          beforeMute[p.source] = p.volume
          p.control(.volume(0))
        } else {
          p.control(.volume(beforeMute[p.source] ?? 50))
        }
      } label: {
        Image(systemName: p.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(
          width: 22)
      }
      .accessibilityLabel(p.volume == 0 ? "Unmute" : "Mute").help(p.volume == 0 ? "Unmute" : "Mute")
      Scrubber(value: Double(p.volume), total: 100, label: "Volume") {
        p.control(.volume(Int($0.rounded())))
      }.frame(width: 76)
    }
  }
  var navigation: some View {
    HStack(spacing: 18) {
      Button("Audio output", systemImage: "hifispeaker.and.homepod") { outputs.toggle() }.help(
        "Audio output"
      ).popover(isPresented: $outputs) { OutputList(p: p) }
      Button("Lyrics", systemImage: lyrics ? "mic.fill" : "mic") {
        withAnimation(reduce ? nil : .smooth) { if p.browser.now { lyrics.toggle() } else { lyrics = true; open() } }
      }.keyboardShortcut("l").help("Show or hide lyrics").accessibilityValue(lyrics ? "On" : "Off")
      Button("Queue", systemImage: queue ? "sidebar.right" : "music.note.list") {
        withAnimation(reduce ? nil : .smooth) { queue.toggle() }
      }.help("Show or hide queue").keyboardShortcut("u").accessibilityValue(queue ? "On" : "Off")
      Button("Mini player", systemImage: "pip") { openWindow(id: "mini") }.help("Mini player")
      Button(
        focus ? "Restore navigation" : "Expand player",
        systemImage: focus ? "chevron.down" : "chevron.up"
      ) {
        withAnimation(reduce ? nil : .smooth) { focus.toggle() }
      }.help(focus ? "Restore navigation" : "Expand player")
    }.labelStyle(.iconOnly)
  }
  var compactVolume: some View {
    Button {
      showVolume.toggle()
    } label: {
      Image(systemName: p.volume == 0 ? "speaker.slash" : "speaker.wave.2")
        .frame(width: 26, height: 30).contentShape(Rectangle())
    }.help("Volume and mute").accessibilityLabel("Volume and mute")
      .popover(isPresented: $showVolume) {
        VStack(spacing: 8) {
          volume
          clock
        }.padding(16).buttonStyle(.plain)
      }
  }

  var body: some View {
    GeometryReader { bounds in
      let width = bounds.size.width
      let compact = width < 1000
      let wing = (width - 244) / 2
      if let song = p.info {
        HStack(spacing: 0) {
          TrackActions(p:p,song:song,compact:compact,art:art,open:open).id(song)
            .frame(maxWidth: compact ? 278 : 410)
            .frame(width: wing, alignment: .leading)
          Transport(p: p).frame(width: 244)
          HStack(spacing: compact ? 16 : 12) {
            if compact {
              compactVolume
            } else {
              clock
              volume
            }
            navigation
          }.fixedSize().frame(width: wing, alignment: .trailing)
        }.frame(width: width, height: 54)
      }
    }.frame(height: 54)
      .padding(.horizontal, 16).padding(.top, 17).padding(.bottom, 11)
      .background(.black.opacity(0.24), in: .rect(cornerRadius: 26))
      .glassEffect(.regular, in: .rect(cornerRadius: 26))
      .overlay(alignment: .top) {
        Scrubber(value: p.time, total: p.duration, label: "Position", commit: p.seek)
          .disabled(p.duration <= 0).padding(.horizontal, 22).offset(y: -6)
          .help(stamp(p.time) + " / " + stamp(p.duration))
      }
      .buttonStyle(.plain).font(.system(size: 16, weight: .medium))
      .onChange(of: p.source) {

        showVolume = false
      }
  }
}

struct OutputList: View {
  let p: Player
  @State private var devices = [AudioDeviceID: String]()
  @State private var selected: AudioDeviceID = 0
  @State private var failure = false
  private let system = AudioObjectID(kAudioObjectSystemObject)
  private func address(
    _ selector: AudioObjectPropertySelector,
    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }
  func refresh() {
    var key = address(kAudioHardwarePropertyDevices)
    var count: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &key, 0, nil, &count) == 0 else {
      failure = true
      return
    }
    var ids = [AudioDeviceID](repeating: 0, count: Int(count) / 4)
    guard AudioObjectGetPropertyData(system, &key, 0, nil, &count, &ids) == 0 else {
      failure = true
      return
    }
    var result = [AudioDeviceID: String]()
    for id in ids {
      var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
      guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &count) == 0, count > 0 else {
        continue
      }
      var name: Unmanaged<CFString>?
      var label = address(kAudioObjectPropertyName)
      count = UInt32(MemoryLayout.size(ofValue: name))
      if AudioObjectGetPropertyData(id, &label, 0, nil, &count, &name) == 0, let name {
        result[id] = name.takeRetainedValue() as String
      }
    }
    devices = result
    key = address(kAudioHardwarePropertyDefaultOutputDevice)
    var output: AudioDeviceID = 0
    count = 4
    if AudioObjectGetPropertyData(system, &key, 0, nil, &count, &output) == 0 { selected = output }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Mac audio output").font(.headline)
      Text("Changes the default output for this Mac.").font(.caption).foregroundStyle(.secondary)
      ForEach(devices.keys.sorted(), id: \.self) { id in
        Button {
          var output = id
          var key = address(kAudioHardwarePropertyDefaultOutputDevice)
          failure = AudioObjectSetPropertyData(system, &key, 0, nil, 4, &output) != 0
          refresh()
        } label: {
          HStack {
            Text(devices[id] ?? "")
            Spacer()
            if selected == id { Image(systemName: "checkmark") }
          }.contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
      if failure { Text("Couldn’t change the Mac output.").foregroundStyle(.orange) }
    }.labelStyle(.titleOnly).font(.body).padding(18).frame(width: 290)
      .task {
        while !Task.isCancelled {
          refresh()
          try? await Task.sleep(for: .seconds(2))
        }
      }
  }
}

struct LikedSongs: View {
  let p: Player
  let open: (LikedTrack?) -> Void
  @State private var query = ""
  var body: some View {
    let songs = p.likes.items
    let matches = songs.filter {
      query.isEmpty
        || [$0.song.title, $0.song.artist, $0.song.album, $0.source].joined(separator: " ")
          .localizedCaseInsensitiveContains(query)
    }
    VStack(alignment: .leading, spacing: 16) {
      HStack(spacing: 10) {
        Button {
          open(nil)
        } label: {
          Image(systemName: "chevron.left").frame(width: 22, height: 24)
        }.buttonStyle(.glass).help("Back").accessibilityLabel("Back")
        Text("Liked Songs").font(.title.bold()).lineLimit(1).minimumScaleFactor(0.75)
        Button("Playlists",systemImage:"music.note.list"){p.showLibrary=true}.buttonStyle(.glass).labelStyle(.iconOnly).help("Playlists, albums and artists")
        Text("\(songs.count)").font(.caption.bold()).monospacedDigit().padding(.horizontal, 8)
          .padding(.vertical, 4).background(.white.opacity(0.14), in: Capsule())
        Spacer(minLength: 4)
        HStack(spacing: 6) {
          Image(systemName: "magnifyingglass")
          TextField("Search", text: $query).textFieldStyle(.plain).accessibilityLabel(
            "Search liked songs")
          if !query.isEmpty {
            Button("Clear", systemImage: "xmark.circle.fill") { query = "" }.buttonStyle(.plain)
              .labelStyle(.iconOnly)
          }
        }.frame(minWidth: 64, maxWidth: 225).padding(.horizontal, 12).padding(.vertical, 9)
          .glassEffect()
      }
      Divider()
      if matches.isEmpty {
        ContentUnavailableView(
          songs.isEmpty ? "No liked songs yet" : "No matching songs",
          systemImage: songs.isEmpty ? "heart" : "magnifyingglass",
          description: Text(
            songs.isEmpty
              ? "Click the heart in the playback bar to save a song here."
              : "Try a different title or artist.")
        ).frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVStack(spacing: 6) {
            ForEach(matches) { item in
              let current = p.streaming && item.source == "YouTube Music" ? p.uri == item.uri : p.info?.key == item.id
              let search = item.file == nil && item.source != "Preview" && item.source != "YouTube Music"
              HStack(spacing: 15) {
                Button {
                  open(item)
                } label: {
                  HStack(spacing: 16) {
                    SavedCover(p: p, item: item)
                    VStack(alignment: .leading, spacing: 4) {
                      Text(item.song.title).font(.headline)
                      Text(item.song.artist).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(search ? "Find recording" : item.source).foregroundStyle(.secondary)
                    if item.song.duration > 0 { Text(
                      String(
                        format: "%d:%02d", Int(item.song.duration) / 60,
                        Int(item.song.duration) % 60)
                    ).monospacedDigit().frame(width: 55) }
                  }.lineLimit(1).contentShape(Rectangle())
                }.help(current ? "Now playing" : search ? "Find in YouTube Music" : "Play song")
                if p.streaming, item.source == "YouTube Music", !current
                {
                  let added = p.upcoming.contains { $0.queueID == item.queueID }
                  Button(
                    added ? "Queued" : "Add to queue",
                    systemImage: added ? "checkmark" : "text.append"
                  ) { p.enqueue(item) }.labelStyle(.iconOnly).disabled(added).help(
                    "Add to Scarrlett queue")
                }
                Button {
                  p.likes.remove(item)
                } label: {
                  Image(systemName: "heart.fill").foregroundStyle(.pink).padding(6)
                }.accessibilityLabel("Unlike " + item.song.title).help("Remove from Liked Songs")
              }.contextMenu{PlaylistAction(player:p,track:item)}.buttonStyle(.plain).padding(.horizontal, 14).padding(.vertical, 10)
                .background(.white.opacity(current ? 0.15 : 0.055), in: .rect(cornerRadius: 16))
            }
          }
        }
      }
    }.frame(maxWidth: 1080, maxHeight: .infinity, alignment: .top).padding(.top, 10).frame(
      maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
  }
}

struct SavedCover: View {
  let p: Player
  let item: LikedTrack
  @State private var local:NSImage?
  var body: some View {
    ZStack {
      if item.source == "Preview" {
        Dusk()
      } else if let image = local ?? (p.info?.key == item.id ? p.cover : nil)
      {
        Image(nsImage: image).resizable().scaledToFill()
      } else if item.image != nil {
        CoverThumb(path:item.image,size:48)
      } else {
        Color.white.opacity(0.1)
        Image(systemName: "music.note")
      }
    }.frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 8))
    .task(id:item.id) {
      local=nil
      let url=p.likes.artwork(item.song)
      let result=await Task.detached(priority:.utility) {
        guard let data=try? Data(contentsOf:url) else { return nil as DecodedArt? }
        return DecodedArt.decode(data,limit:112)
      }.value
      if let result,!Task.isCancelled { local=NSImage(cgImage:result.image,size:.zero) }
    }
  }
}
