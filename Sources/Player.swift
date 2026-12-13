import SwiftUI
import AVFoundation
import UniformTypeIdentifiers

struct Line {
    let time: Double
    let words: String

    static func parse(_ input: String) -> [Line] {
        input.components(separatedBy: .newlines).flatMap { row -> [Line] in
            let parts = row.components(separatedBy: "]")
            guard let words = parts.last else { return [] }
            return parts.dropLast().compactMap { tag in
                let fields = tag.dropFirst().split(separator: ":")
                guard tag.first == "[", fields.count == 2,
                      let m = Int(fields[0]), m >= 0, let s = Double(fields[1]),
                      (0..<60).contains(s) else { return nil }
                return Line(time: Double(m)*60+s, words: words.trimmingCharacters(in: .whitespaces))
            }
        }.sorted { $0.time < $1.time }
    }
}

@MainActor @Observable final class Player {
    var tracks: [URL] = []
    var index = 0
    var audio: AVAudioPlayer?
    var time = 0.0
    var playing = false
    var lines: [Line] = []
    var error = ""
    var active: Int? { lines.lastIndex { $0.time <= time } }

    func load(_ i: Int, start: Bool = true) {
        guard tracks.indices.contains(i) else { return }
        audio?.stop()
        audio = nil
        playing = false
        index = i
        time = 0
        lines = []
        error = ""
        let url = tracks[i]
        do {
            audio = try AVAudioPlayer(contentsOf: url)
            if let lrc = try? String(contentsOf: url.deletingPathExtension().appendingPathExtension("lrc"), encoding: .utf8) {
                lines = Line.parse(lrc)
            }
            if start { toggle() }
        } catch { self.error = "Cannot play " + url.lastPathComponent }
    }

    func toggle() {
        guard let audio else { return }
        if audio.isPlaying { audio.pause() }
        else {
            if time >= audio.duration { seek(0) }
            if !audio.play() { error = "Playback unavailable" }
        }
        playing = audio.isPlaying
    }

    func seek(_ value: Double) {
        guard let audio else { return }
        time = min(value, audio.duration)
        audio.currentTime = time
    }

    func tick() {
        guard playing, let audio else { return }
        if audio.isPlaying { time = audio.currentTime }
        else if index+1 < tracks.count { load(index+1) }
        else { playing = false; time = audio.duration }
    }

    func openFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.audio, UTType(filenameExtension: "m3u8")!, UTType(filenameExtension: "m3u")!]
        guard panel.runModal() == .OK else { return }
        var items = [URL]()
        for url in panel.urls {
            if ["m3u","m3u8"].contains(url.pathExtension.lowercased()) {
                guard let list = try? String(contentsOf: url, encoding: .utf8) else { continue }
                for entry in list.components(separatedBy: .newlines)
                    where !entry.isEmpty && !entry.hasPrefix("#") && !entry.contains("://") {
                    let file = URL(fileURLWithPath: entry, relativeTo: url.deletingLastPathComponent()).standardizedFileURL
                    if let type = UTType(filenameExtension: file.pathExtension), type.conforms(to: .audio) { items.append(file) }
                }
            } else { items.append(url) }
        }
        guard !items.isEmpty else { error = "No local audio files found"; return }
        tracks = items
        load(0, start: false)
    }

    func save() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Scarrlett.m3u8"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try tracks.map { $0.path }.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
        } catch { self.error = error.localizedDescription }
    }
}
