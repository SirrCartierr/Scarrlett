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

  var body: some View {
    VStack(spacing: 20) {
      HStack {
        Text("Scarrlett").font(.system(size: 24, weight: .medium, design: .serif)).italic()
        Spacer()
        Picker("Source", selection: $source) {
          ForEach(["Local", "Apple Music", "YouTube"], id: \.self) { Text($0) }
        }.labelsHidden().pickerStyle(.segmented).fixedSize()
        Spacer()
        HStack {
          Button("Queue", systemImage: "list.bullet") { withAnimation { showQueue.toggle() } }
          Button("Export", systemImage: "square.and.arrow.up", action: p.save).disabled(
            p.tracks.isEmpty)
          Button("Open", systemImage: "plus", action: p.openFiles).keyboardShortcut("o")
        }.labelStyle(.iconOnly).buttonStyle(.glass).opacity(source == "Local" ? 1 : 0).disabled(
          source != "Local")
      }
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
                ForEach(p.tracks.indices, id: \.self) { i in
                  Button {
                    p.load(i)
                  } label: {
                    Label(
                      p.tracks[i].deletingPathExtension().lastPathComponent,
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
          .disabled(p.audio == nil).accessibilityLabel("Position")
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
        } else {
          ZStack {
            ForEach(0..<18, id: \.self) { n in
              Ellipse().stroke(.primary.opacity(0.22), lineWidth: 0.8)
                .frame(width: 84, height: 166).rotationEffect(.degrees(Double(n) * 10))
            }
          }.rotationEffect(.degrees(p.time * 4)).frame(height: 170)
          Text(p.tracks[p.index].deletingPathExtension().lastPathComponent)
            .font(.system(size: 32, design: .serif)).lineLimit(2)
        }
      }
    } else {
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 22) {
            ForEach(p.lines.indices, id: \.self) { i in
              Button(p.lines[i].words.isEmpty ? "♪" : p.lines[i].words) { p.seek(p.lines[i].time) }
                .buttonStyle(.plain).font(.system(size: 36, weight: .medium, design: .serif))
                .opacity(i == p.active ? 1 : 0.55).id(i)
            }
          }.padding(.vertical, 100)
        }.id(p.index).onChange(of: p.active) {
          if let i = p.active { withAnimation { proxy.scrollTo(i, anchor: .center) } }
        }
      }
    }
  }
}

struct Backdrop: NSViewRepresentable {
  func makeNSView(context: Context) -> NSVisualEffectView {
    let v = NSVisualEffectView()
    v.blendingMode = .behindWindow
    v.material = .underWindowBackground
    v.state = .active
    return v
  }
  func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}
