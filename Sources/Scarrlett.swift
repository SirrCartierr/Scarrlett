import Combine
import MusicKit
import SwiftUI

@main struct Scarrlett: App {
  var body: some Scene {
    Window("Scarrlett", id: "player") {
      Deck().containerBackground(.clear, for: .window)
        .onAppear {
          NSApp.setActivationPolicy(.regular)
          NSApp.activate(ignoringOtherApps: true)
        }
    }.windowStyle(.hiddenTitleBar).defaultSize(width: 930, height: 590)
  }
}

struct Deck: View {
  @State private var p = Player()
  private let clock = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

  func stamp(_ t: Double) -> String {
    String(format: "%d:%02d", Int(t) / 60, Int(t) % 60)
  }

  @State private var library = Library()
  @AppStorage("source") private var source = "Local"
  @State private var showQueue = false
  @Namespace private var tabs
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var sourceBar: some View {
    HStack(spacing: 2) {
      ForEach(["Local", "Apple Music", "YouTube"], id: \.self) { name in
        Button {
          withAnimation(reduceMotion ? nil : .snappy(duration: 0.23)) { source = name }
        } label: {
          Text(name).font(.system(size: 13, weight: .medium))
            .foregroundStyle(source == name ? .primary : .secondary)
            .padding(.horizontal, 15).padding(.vertical, 7).contentShape(Capsule())
            .background {
              if source == name {
                Capsule().fill(.primary.opacity(0.12)).matchedGeometryEffect(id: "source", in: tabs)
              }
            }
        }.buttonStyle(.plain).accessibilityAddTraits(source == name ? .isSelected : [])
      }
    }.padding(4).glassEffect()
  }

  var body: some View {
    VStack(spacing: 20) {
      HStack {
        Text("Scarrlett").font(.system(size: 24, weight: .medium, design: .serif)).italic()
        Spacer()
        Spacer()
        HStack {
          Button("Queue", systemImage: "list.bullet") { withAnimation { showQueue.toggle() } }
          Button("Export", systemImage: "square.and.arrow.up", action: p.save).disabled(
            p.tracks.isEmpty)
          Button("Open", systemImage: "plus", action: p.openFiles).keyboardShortcut("o")
        }.labelStyle(.iconOnly).buttonStyle(.glass).opacity(source == "Local" ? 1 : 0).disabled(
          source != "Local")
      }.overlay { sourceBar }
      Group {
        if source == "Local" {
          local
        } else if source == "YouTube" {
          VideoPane()
        } else if Bundle.main.object(forInfoDictionaryKey: "NSAppleMusicUsageDescription") == nil {
          Text("MusicKit setup required").foregroundStyle(.secondary)
        } else {
          MusicPane(library: library, state: library.player.state, queue: library.player.queue)
        }
      }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    .padding(28).frame(minWidth: 760, minHeight: 460)
    .background(Backdrop().ignoresSafeArea())
    .onChange(of: source) { old, _ in
      if p.playing { p.toggle() }
      if old == "Apple Music" && library.connected { library.player.pause() }
    }.onReceive(clock) { _ in p.tick() }
  }

  var local: some View {
    VStack(spacing: 16) {
      HStack(spacing: 24) {
        if showQueue {
          VStack(alignment: .leading, spacing: 14) {
            Text("Queue · " + String(p.tracks.count)).font(.headline)
            ScrollView {
              LazyVStack(alignment: .leading) {
                ForEach(Array(p.tracks.enumerated()), id: \.offset) { i, track in
                  Button {
                    p.load(i)
                  } label: {
                    Label(
                      track.deletingPathExtension().lastPathComponent,
                      systemImage: i == p.index ? "waveform" : "music.note"
                    )
                    .lineLimit(1).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                      .primary.opacity(i == p.index ? 0.16 : 0), in: .rect(cornerRadius: 12))
                  }.buttonStyle(.plain)
                }
              }
            }

          }.padding(20).frame(width: 260).glassEffect(.regular, in: .rect(cornerRadius: 28))
        }
        lyrics.frame(maxWidth: .infinity, maxHeight: .infinity)
      }
      if !p.error.isEmpty { Text(p.error) }
      if !p.tracks.isEmpty {
        HStack(spacing: 18) {
          Button("Previous", systemImage: "backward.fill") { p.load(p.index - 1) }.disabled(
            p.index == 0)
          Button(
            p.playing ? "Pause" : "Play", systemImage: p.playing ? "pause.fill" : "play.fill",
            action: p.toggle
          )
          .keyboardShortcut(.space, modifiers: []).disabled(p.audio == nil)
          Button("Next", systemImage: "forward.fill") { p.load(p.index + 1) }.disabled(
            p.index + 1 >= p.tracks.count)
          Text(stamp(p.time))
          Slider(
            value: Binding(get: { p.time }, set: { p.seek($0) }),
            in: 0...max(0.01, p.audio?.duration ?? 0)
          )
          .tint(.primary).disabled(p.audio == nil).accessibilityLabel("Position")
          Text(stamp(p.audio?.duration ?? 0))
        }.buttonStyle(.plain).labelStyle(.iconOnly).font(.title3).monospacedDigit().padding(22)
          .glassEffect()
      }
    }
  }

  @ViewBuilder var lyrics: some View {
    if p.lines.isEmpty {
      VStack(spacing: 20) {
        if p.tracks.isEmpty {
          Button("Open music", systemImage: "music.note", action: p.openFiles)
            .buttonStyle(.glass).controlSize(.extraLarge)
        } else if let track = p.tracks.indices.contains(p.index) ? p.tracks[p.index] : nil {
          ZStack {
            ForEach(0..<18, id: \.self) { n in
              Ellipse().stroke(.primary.opacity(0.22), lineWidth: 0.8)
                .frame(width: 84, height: 166).rotationEffect(.degrees(Double(n) * 10))
            }
          }.rotationEffect(.degrees(p.time * 4)).frame(height: 170)
          Text(track.deletingPathExtension().lastPathComponent)
            .font(.system(size: 32, design: .serif)).lineLimit(2)
        }
      }
    } else {
      let lines = p.lines
      let active = p.active
      GeometryReader { bounds in
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 22) {
              ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                Button(line.words.isEmpty ? "♪" : line.words) { p.seek(line.time) }
                  .buttonStyle(.plain)
                  .font(
                    .system(
                      size: min(36, max(24, bounds.size.width / 20)), weight: .medium,
                      design: .serif)
                  )
                  .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                  .opacity(i == active ? 1 : 0.44).id(i)
              }
            }.padding(.horizontal, bounds.size.width * 0.065)
              .padding(.vertical, max(0, bounds.size.height / 2 - 21))
          }.scrollIndicators(.hidden)
            .mask(
              LinearGradient(
                stops: [
                  .init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                  .init(color: .black, location: 0.82), .init(color: .clear, location: 1),
                ], startPoint: .top, endPoint: .bottom)
            )
            .onChange(of: active, initial: true) { _, row in
              if let row {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) {
                  proxy.scrollTo(row, anchor: .center)
                }
              }
            }
        }
      }.id(p.audio?.url)
    }
  }
}

struct Backdrop: NSViewRepresentable {
  func makeNSView(context: Context) -> NSVisualEffectView {
    let v = NSVisualEffectView()
    v.blendingMode = .behindWindow
    v.material = .popover
    v.state = .active
    return v
  }
  func updateNSView(_ view: NSVisualEffectView, context: Context) {
    view.window?.isOpaque = false
    view.window?.backgroundColor = .clear
  }
}
