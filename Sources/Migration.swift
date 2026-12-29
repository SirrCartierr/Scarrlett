import SwiftUI
import UniformTypeIdentifiers

extension TransferList {
  static func csv(_ data: Data, name: String) throws -> [Self] {
    guard var text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
    else { throw CocoaError(.fileReadInapplicableStringEncoding) }
    if text.first == "\u{feff}" { text.removeFirst() }
    let header = text.prefix { !$0.isNewline }
    let separators: [Character] = [",", ";", "\t"]
    let separator =
      separators.max { a, b in header.filter { $0 == a }.count < header.filter { $0 == b }.count }
      ?? ","
    var rows = [[String]]()
    var row = [String]()
    var field = ""
    var quoted = false
    var afterQuote = false
    for c in text + "\n" {
      if quoted {
        if c == "\"" {
          quoted = false
          afterQuote = true
        } else {
          field.append(c)
        }
      } else if c == separator || c.isNewline {
        row.append(field.trimmingCharacters(in: .whitespacesAndNewlines))
        field = ""
        afterQuote = false
        if c.isNewline {
          if !row.allSatisfy({ $0.isEmpty }) { rows.append(row) }
          row = []
        }
      } else if c == "\"" && (afterQuote || field.isEmpty) {
        if afterQuote { field.append(c) }
        quoted = true
        afterQuote = false
      } else {
        field.append(c)
      }
    }
    guard !quoted, let first = rows.first else { throw CocoaError(.fileReadCorruptFile) }
    let keys = first.map { $0.lowercased().filter { $0.isLetter } }
    func column(_ names: String...) -> Int? { names.compactMap { keys.firstIndex(of: $0) }.first }
    guard let title = column("trackname", "tracktitle", "title", "songname", "song", "track"),
      let artist = column(
        "artistnames", "artistname", "artists", "artist", "trackartist", "trackartists",
        "artistnamestring")
    else { throw CocoaError(.fileReadCorruptFile) }
    let album = column("albumname", "album")
    let group = column("playlistname", "playlist")
    var lists = [Self]()
    var index = [String: Int]()
    for fields in rows.dropFirst() {
      func get(_ i: Int?) -> String {
        guard let i, fields.indices.contains(i) else { return "" }
        return fields[i]
      }
      let key = get(group).isEmpty ? name : get(group)
      if index[key] == nil {
        index[key] = lists.count
        lists.append(Self(id: UUID().uuidString, name: key))
      }
      guard let i = index[key] else { continue }
      if get(title).isEmpty || get(artist).isEmpty {
        lists[i].omitted += 1
        continue
      }
      lists[i].tracks.append(
        SongInfo(title: get(title), artist: get(artist), album: get(album), duration: 0))
    }
    return lists.filter { !$0.tracks.isEmpty }
  }
  static func load(_ urls: [URL]) throws -> ([Self], [String]) {
    var found = [Self]()
    var failed = [String]()
    for url in urls {
      try Task.checkCancellation()
      do {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let lists =
          try url.pathExtension.lowercased() == "csv"
          ? csv(data, name: url.deletingPathExtension().lastPathComponent) : archive(data)
        if lists.isEmpty { failed.append(url.lastPathComponent) }
        found += lists
      } catch { failed.append(url.lastPathComponent) }
    }
    return (found, failed)
  }
}
struct TransferReceipt: Identifiable, Codable {
  var id = UUID(), date = Date()
  let name: String, count: Int, skipped: Int, export: Bool
}
struct MatchRow: Identifiable {
  let id = UUID()
  let source: SongInfo
  var recording: SavedRecording?
  var failed = false
}
struct TransferReview: Identifiable {
  let id = UUID()
  let name: String, omitted: Int
  var rows: [MatchRow]
  func recordings(unique: Bool) -> [SavedRecording] {
    var seen = Set<String>()
    return rows.compactMap(\.recording).filter { !unique || seen.insert($0.video).inserted }
  }
}
@MainActor @Observable final class Migration {
  var files = [TransferList]()
  var selected = Set<String>()
  var review = [TransferReview]()
  var history = [TransferReceipt]()
  var note = ""
  var busy = false
  var progress: Double?
  var skipRepeats = false
  var task: Task<Void, Never>?
  private var defaults: UserDefaults?
  private var key = ""
  func start(_ p: Player) {
    defaults = p.library.defaults
    key = "transfers139." + (p.library.owner?.uuidString ?? "guest")
    history =
      (try? JSONDecoder().decode(
        [TransferReceipt].self, from: defaults?.data(forKey: key) ?? Data())) ?? []
  }
  func record(_ items: [TransferReceipt]) {
    history = Array((items + history).prefix(50))
    defaults?.set(try? JSONEncoder().encode(history), forKey: key)
  }
  func clear() {
    history = []
    defaults?.removeObject(forKey: key)
  }
  func run(_ work: @escaping @MainActor () async throws -> Void) {
    guard !busy else { return }
    busy = true
    task = Task {
      defer {
        busy = false
        task = nil
      }
      do { try await work() } catch {
        note = Task.isCancelled ? "Cancelled" : "Could not read playlists. Try again."
      }
    }
  }
  func choose() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.json, .commaSeparatedText]
    panel.allowsMultipleSelection = true
    guard panel.runModal() == .OK else { return }
    let urls = panel.urls
    run { [self] in
      note = "Reading files…"
      let parsing = Task.detached(priority: .userInitiated) { try TransferList.load(urls) }
      let (lists, bad) = try await withTaskCancellationHandler {
        try await parsing.value
      } onCancel: {
        parsing.cancel()
      }
      try Task.checkCancellation()
      files = lists
      selected = Set(lists.map(\.id))
      note =
        bad.isEmpty
        ? "" : "No usable tracks in " + bad.joined(separator: ", ") + ". Check the file format."
    }
  }
  static func search(_ query: String) async throws -> [SavedRecording] {
    try await MusicAPI.shared.get(.search(query, .song)).songs.compactMap { SavedRecording($0) }
  }
  func prepare(
    _ lists: [TransferList],
    lookup: @escaping @MainActor (String) async throws -> [SavedRecording] = Migration.search
  ) async throws {
    let total = lists.reduce(0) { $0 + $1.tracks.count }
    skipRepeats = false
    defer { progress = nil }
    var done = 0
    var output = [TransferReview]()
    var cache = [String: [SavedRecording]]()
    for list in lists {
      var rows = [MatchRow]()
      for song in list.tracks {
        try Task.checkCancellation()
        progress = Double(done) / Double(max(total, 1))
        done += 1
        note = "Matching \(done) of \(total) · " + list.name
        let query = song.title + " " + song.artist
        var row = MatchRow(source: song)
        do {
          if cache[query] == nil { cache[query] = try await lookup(query) }
          row.recording =
            (cache[query] ?? []).compactMap { r -> (SavedRecording, Int)? in
              guard let rank = TransferList.score(song, r.song) else { return nil }
              return (r, rank)
            }.max(by: { $0.1 < $1.1 })?.0
        } catch {
          try Task.checkCancellation()
          row.failed = true
        }
        rows.append(row)
      }
      output.append(TransferReview(name: list.name, omitted: list.omitted, rows: rows))
    }
    try Task.checkCancellation()
    review = output
    note = ""
  }
  func save(_ p: Player) {
    guard !busy, !review.isEmpty else { return }
    var values = [LibraryValue]()
    var receipts = [TransferReceipt]()
    for list in review {
      let recordings = list.recordings(unique: skipRepeats)
      let mix = Mix(name: String(list.name.prefix(160)))
      if !recordings.isEmpty {
        values.append(.mix(mix))
        for (i, r) in recordings.enumerated() {
          values.append(.entry(MixEntry(mix: mix.id, rank: Double(i + 1) * 1024, recording: r)))
        }
      }
      receipts.append(
        TransferReceipt(
          name: mix.name, count: recordings.count,
          skipped: list.rows.count + list.omitted - recordings.count, export: false))
    }
    guard !values.isEmpty else { return }
    guard p.library.edit(values) else {
      note = p.library.issue
      return
    }
    record(receipts)
    note =
      "Imported \(receipts.reduce(0){$0+$1.count}) tracks · Skipped \(receipts.reduce(0){$0+$1.skipped})"
    review = []
    files = []
    selected = []
  }
}

struct TransferPanel: View {
  let m: Migration, p: Player
  @State private var unmatched = false
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Label("Transfer Your Music", systemImage: "arrow.left.arrow.right").font(.headline)
        Spacer()
        if m.busy {
          ProgressView().controlSize(.small).padding(.trailing, 86)
        } else if m.review.isEmpty {
          Button("Choose files…") { m.choose() }
        }
      }
      if let progress = m.progress {
        ProgressView(value: progress).accessibilityLabel("Matching tracks")
      }
      if m.review.isEmpty && !m.busy {
        Text(
          "Import Spotify playlist JSON or CSV files without signing in. CSV needs title and artist columns."
        ).font(.callout).foregroundStyle(.secondary)
        Link(
          "Get Spotify account data",
          destination: URL(string: "https://www.spotify.com/account/privacy/")!
        ).buttonStyle(.plain).foregroundStyle(.tint)
        if !m.files.isEmpty {
          HStack {
            Button("Select all") { m.selected = Set(m.files.map(\.id)) }
            Button("Clear selection") { m.selected = [] }
          }
          ForEach(m.files) { list in
            Toggle(
              isOn: Binding(
                get: { m.selected.contains(list.id) },
                set: { on in
                  if on { m.selected.insert(list.id) } else { m.selected.remove(list.id) }
                })
            ) {
              Text(list.name).lineLimit(1)
              Text("\(list.tracks.count)").foregroundStyle(.secondary)
            }.toggleStyle(.checkbox)
          }
          Text("Matching sends titles and artists to YouTube Music. Review results before saving.")
            .font(.caption).foregroundStyle(.secondary)
          Button("Find matches") {
            let chosen = m.files.filter { m.selected.contains($0.id) }
            m.run { try await m.prepare(chosen) }
          }.disabled(m.selected.isEmpty)
        }
      } else if !m.review.isEmpty {
        let count = m.review.reduce(0) { $0 + $1.rows.filter { $0.recording != nil }.count }
        let repeats = count - m.review.reduce(0) { $0 + $1.recordings(unique: true).count }
        if repeats > 0 {
          Toggle(
            "Skip repeated tracks (\(repeats))",
            isOn: Binding(get: { m.skipRepeats }, set: { m.skipRepeats = $0 }))
        }
        Text("\(count-(m.skipRepeats ? repeats:0)) tracks ready to import").font(
          .callout.weight(.medium))
        Toggle("Show unmatched only", isOn: $unmatched)
        ForEach(m.review.indices, id: \.self) { i in
          ReviewGroup(m: m, index: i, unmatched: unmatched).id(m.review[i].id)
        }
        HStack {
          Button("Import matched tracks") { m.save(p) }.disabled(count == 0)
          Button("Back") {
            m.review = []
            m.note = ""
          }
        }
        Text("Only matched tracks are saved to new playlists. Empty playlists are skipped.").font(
          .caption
        ).foregroundStyle(.secondary)
      }
    }.disabled(m.busy).overlay(alignment: .topTrailing) {
      if m.busy { Button("Cancel") { m.task?.cancel() } }
    }
    if !m.note.isEmpty { Text(m.note).font(.callout) }
    if !m.history.isEmpty {
      DisclosureGroup("Transfer history") {
        VStack(alignment: .leading, spacing: 10) {
          ForEach(m.history) { item in
            HStack {
              Image(systemName: item.export ? "arrow.up.right" : "arrow.down.left")
              VStack(alignment: .leading) {
                Text(item.name).lineLimit(1)
                Text(item.date.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                  .foregroundStyle(.secondary)
              }
              Spacer()
              Text("\(item.count) copied · \(item.skipped) skipped").font(.caption)
            }
          }
          Button("Clear history") { m.clear() }
        }.padding(.top, 10)
      }
    }
  }
}

private struct ReviewGroup: View {
  let m: Migration, index: Int, unmatched: Bool
  @State private var limit = 20
  @State private var open = true
  var body: some View {
    if m.review.indices.contains(index) {
      let list = m.review[index]
      let missing = list.rows.filter { $0.recording == nil }.count
      let visible = list.rows.indices.filter { !unmatched || list.rows[$0].recording == nil }
      DisclosureGroup(isExpanded: $open) {
        VStack(alignment: .leading, spacing: 10) {
          if list.omitted > 0 { Text("\(list.omitted) unsupported items skipped").font(.caption) }
          ForEach(visible.prefix(limit), id: \.self) { j in
            Divider()
            MatchEditor(row: list.rows[j]) { new in
              guard m.review.indices.contains(index), m.review[index].id == list.id else { return }
              m.review[index].rows[j].recording = new
              m.review[index].rows[j].failed = false
            }.id(list.rows[j].id)
          }
          if visible.count > limit { Button("Show more") { limit += 20 } }
        }
      } label: {
        HStack {
          Text(list.name).bold().lineLimit(1)
          Spacer()
          Text("\(list.rows.count-missing)/\(list.rows.count) matched").font(.caption)
        }
      }
    }
  }
}
private struct MatchEditor: View {
  let row: MatchRow, choose: (SavedRecording?) -> Void
  @State private var editing = false
  @State private var query = ""
  @State private var results = [SavedRecording]()
  @State private var search: Task<Void, Never>?
  @State private var status = ""
  func find() {
    search?.cancel()
    status = "Searching…"
    results = []
    search = Task {
      do {
        let hits = try await Migration.search(query)
        try Task.checkCancellation()
        results = Array(hits.prefix(8))
        status = results.isEmpty ? "No results" : ""
      } catch { if !Task.isCancelled { status = "Search failed. Try again." } }
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        VStack(alignment: .leading) {
          Text(row.source.title + " · " + row.source.artist).lineLimit(2)
          if let track = row.recording {
            Label(
              track.song.title + " · " + track.song.artist + " · " + track.song.album,
              systemImage: "checkmark.circle"
            ).font(.caption).foregroundStyle(.secondary).lineLimit(2)
          } else {
            Text(row.failed ? "Search failed" : "Unmatched").font(.caption).foregroundStyle(.orange)
          }
        }
        Spacer()
        Button(editing ? "Close" : "Edit") {
          editing.toggle()
          if editing {
            query = row.source.title + " " + row.source.artist
            find()
          } else {
            search?.cancel()
          }
        }
      }
      if editing {
        HStack {
          TextField("Title or artist", text: $query).onSubmit { find() }
          Button("Search") { find() }
          Button("Skip") {
            choose(nil)
            editing = false
          }
        }
        if !status.isEmpty { Text(status).font(.caption) }
        ForEach(results.indices, id: \.self) { i in
          let hit = results[i]
          Button {
            choose(hit)
            editing = false
          } label: {
            Label(
              hit.song.title + " · " + hit.song.artist + " · " + hit.song.album,
              systemImage: "plus.circle"
            ).lineLimit(2).multilineTextAlignment(.leading)
          }.buttonStyle(.plain)
        }
      }
    }.onDisappear { search?.cancel() }
  }
}
