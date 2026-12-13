import SwiftUI
import Combine

@main struct Scarrlett: App {
    var body: some Scene {
        Window("Scarrlett", id: "player") {
            Deck().preferredColorScheme(.dark)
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
        String(format: "%d:%02d", Int(t)/60, Int(t)%60)
    }

    var body: some View {
        VStack(spacing: 24) {
            HStack {
                Label("Scarrlett", systemImage: "waveform").font(.title2.bold())
                Spacer()
                Menu("Open externally") {
                    Link("Apple Music", destination: URL(string: "https://music.apple.com")!)
                    Link("Spotify", destination: URL(string: "https://open.spotify.com")!)
                    Link("YouTube Music", destination: URL(string: "https://music.youtube.com")!)
                }.fixedSize()
                Button("Export playlist", action: p.save).disabled(p.tracks.isEmpty)
                Button("Open music", action: p.openFiles).keyboardShortcut("o").buttonStyle(.glassProminent)
            }
            HStack(spacing: 36) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("QUEUE   /   " + String(p.tracks.count)).font(.caption.bold()).tracking(2)
                    ScrollView {
                        LazyVStack(alignment: .leading) {
                            ForEach(p.tracks.indices, id: \.self) { i in
                                Button { p.load(i) } label: {
                                    Label(p.tracks[i].deletingPathExtension().lastPathComponent,
                                          systemImage: i == p.index ? "waveform" : "music.note")
                                        .lineLimit(1).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                        .background(.white.opacity(i == p.index ? 0.16 : 0), in: .rect(cornerRadius: 12))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    if !p.error.isEmpty { Text(p.error).foregroundStyle(.yellow) }
                }.padding(20).frame(width: 260).glassEffect(.regular, in: .rect(cornerRadius: 28))
                lyrics.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            HStack(spacing: 18) {
                Button("Previous", systemImage: "backward.fill") { p.load(p.index-1) }.disabled(p.index == 0)
                Button(p.playing ? "Pause" : "Play", systemImage: p.playing ? "pause.fill" : "play.fill", action: p.toggle)
                    .keyboardShortcut(.space, modifiers: []).disabled(p.audio == nil)
                Button("Next", systemImage: "forward.fill") { p.load(p.index+1) }.disabled(p.index+1 >= p.tracks.count)
                Text(stamp(p.time))
                Slider(value: Binding(get: { p.time }, set: { p.seek($0) }), in: 0...max(0.01, p.audio?.duration ?? 0))
                    .disabled(p.audio == nil).accessibilityLabel("Position")
                Text(stamp(p.audio?.duration ?? 0))
            }.buttonStyle(.plain).labelStyle(.iconOnly).font(.title3).monospacedDigit().padding(22).glassEffect()
        }
        .tint(.pink).padding(32).frame(minWidth: 790, minHeight: 480)
        .background {
            ZStack {
                LinearGradient(colors: [.indigo, .black, .purple.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(.pink.opacity(0.52)).blur(radius: 100).offset(x: 170, y: -150)
            }.ignoresSafeArea()
        }.onReceive(clock) { _ in p.tick() }
    }

    @ViewBuilder var lyrics: some View {
        if p.lines.isEmpty {
            VStack(spacing: 20) {
                Image(systemName: "quote.bubble.fill").font(.system(size: 44))
                Text(p.tracks.isEmpty ? "Follow every word" : "No timed lyrics").font(.largeTitle.bold())
                Text("Open a song with a matching .lrc file in the same folder.\nFor example, Midnight.mp3 and Midnight.lrc.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary)
                Button("Choose music or playlist", action: p.openFiles).buttonStyle(.glass)
            }
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        ForEach(p.lines.indices, id: \.self) { i in
                            Button(p.lines[i].words.isEmpty ? "♪" : p.lines[i].words) { p.seek(p.lines[i].time) }
                                .buttonStyle(.plain).font(.system(size: 32, weight: .bold, design: .rounded))
                                .opacity(i == p.active ? 1 : 0.48).id(i)
                        }
                    }.padding(.vertical, 100)
                }.id(p.index).onChange(of: p.active) {
                    if let i = p.active { withAnimation { proxy.scrollTo(i, anchor: .center) } }
                }
            }
        }
    }
}
