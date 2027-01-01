import CryptoKit
import Foundation

struct SongInfo: Codable, Hashable, Sendable {
  var title: String
  var artist: String
  var album: String
  var duration: Double
  var key: String {
    let value = [artist, title, album, String(duration.rounded())].joined(separator: "\u{1f}")
    return SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
  }
}

struct Line: Equatable, Sendable, Codable {
  struct Word: Equatable, Sendable, Codable {
    let time: Double
    let text: String
    var end: Double? = nil
  }
  var time: Double
  var words: String
  var translation = ""
  var syllables: [Word] = []
  var pronunciation = ""
  var language = ""
  var finish: Double? = nil
  var translations:[String:String]?
  var romanCues:[Word]?

  static func timestamp(_ tag: Substring) -> Double? {
    let fields = tag.split(separator: ":", omittingEmptySubsequences: false)
    guard fields.count == 2, let m = Double(fields[0]), m >= 0, m < 100000, m.rounded() == m,
      let s = Double(fields[1]), (0..<60).contains(s)
    else { return nil }
    return m * 60 + s
  }

  static func parse(_ input: String) -> [Line] {
    var lines = [Line]()
    var offset = 0.0
    for row in input.components(separatedBy: .newlines) {
      var rest = row.trimmingCharacters(
        in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{feff}")))[...]
      var times = [Double]()
      while rest.first == "[", let end = rest.firstIndex(of: "]") {
        let tag = rest[rest.index(after: rest.startIndex)..<end]
        if let time = timestamp(tag) {
          times.append(time)
        } else if tag.lowercased().hasPrefix("offset:"), let n = Double(tag.dropFirst(7)),
          abs(n) < 3_600_000
        {
          offset = n / 1000
        } else if !times.isEmpty {
          break
        }
        rest = rest[rest.index(after: end)...].drop(while: { $0 == " " })
      }
      guard let first = times.first else { continue }
      let markers = rest.matches(of: /<(\d+:\d+(?:\.\d+)?)>/)
      let text = rest.replacing(/<\d+:\d+(?:\.\d+)?>/, with: "").trimmingCharacters(
        in: .whitespaces)
      for time in times {
        var parts = [Word]()
        if markers.first?.range.lowerBound == rest.startIndex {
          for (i, mark) in markers.enumerated() {
            guard let start = timestamp(mark.output.1) else { continue }
            let end = i + 1 < markers.count ? markers[i + 1].range.lowerBound : rest.endIndex
            parts.append(
              .init(time: start + time - first, text: String(rest[mark.range.upperBound..<end])))
          }
        }
        lines.append(Line(time: time, words: text, syllables: parts))
      }
    }
    var result = [Line]()
    for var line in lines.sorted(by: { $0.time < $1.time }) {
      line.time -= offset
      line.syllables = line.syllables.map { .init(time: $0.time - offset, text: $0.text) }
      if result.last?.time == line.time {
        let i = result.count - 1
        if result[i].words.isEmpty {
          result[i] = line
        } else if line.words != result[i].words && !line.words.isEmpty {
          result[i].translation = line.words
        }
      } else {
        result.append(line)
      }
    }
    return result
  }

  var romanized: String {
    guard
      words.unicodeScalars.contains(where: {
        $0.value > 0x024F && CharacterSet.letters.contains($0)
      }),
      let latin = words.applyingTransform(.toLatin, reverse: false), latin != words
    else { return "" }
    return latin
  }
}

struct LyricSheet: Sendable, Codable {
  var lines: [Line] = []
  var plain = ""
  var credit = ""
  var status = ""
  var empty: Bool { lines.isEmpty && plain.isEmpty }

  static func file(_ key: String) -> URL {
    URL.applicationSupportDirectory.appending(path: "Scarrlett/Lyrics/\(key).lrc")
  }

  var approximate = false
  var sourceURL: URL?
  var recordingID:Int? = nil
  var author = ""
  var authorURL: URL?
  var plainRows:[Line]?
  var sourceVariant:String?
  var wordFormat:Bool?
  var quality: Int {
    if lines.contains(where: { $0.syllables.count > 1 && $0.cues.count > 1 }) { return 3 }
    return lines.isEmpty ? (plain.isEmpty ? 0 : 1) : 2
  }
  var timingLabel: String {
    if approximate { return "Alternate recording · Approximate sync" }
    return switch quality {
    case 3: "Word synced"
    case 2: "Line synced"
    case 1: "Plain text"
    default: ""
    }
  }
}

extension SongInfo {
  var edition: Set<String> {
    let s = title.lowercased()
    var tags=Set(["live","acoustic","instrumental","explicit","clean","remix","sped up","slowed","karaoke","radio edit"].filter { tag in
      s.range(of:"(?i)(?:[\\[(–—-]\\s*|\\bversion\\s+)" + tag + "\\b",options:.regularExpression) != nil
    })
    for tag in ["live","acoustic","instrumental","clean","explicit","remix","sped up","slowed","karaoke","radio edit"] {
      if s.range(of:"(?i)\\b"+tag+"(?: version)?(?:\\s*[\\]\\)]|$)",options:.regularExpression) != nil {tags.insert(tag)}
    }
    // YouTube sometimes puts the version only on the single, after the featured credit.
    if album.contains(/(?i)[(\[][^)\]]*\bremix\b[^)\]]*[)\]]\s*$/)
        || title.contains(/(?i)\bremix\s+(?:feat\.?|ft\.?|featuring)\s/) {
      tags.insert("remix")
    }
    return tags
  }
  var bareTitle: String {
    let clean = title
      .replacing(/(?i)\s*\|\s*vevo\b.*$/,with:"")
      .replacing(/(?i)(?:\s+|\s*[(\[])(?:feat\.? |ft\.? |featuring ).*$/, with: "")
      .replacing(
        /(?i)\s*(?:[-–—]|\(|\[)\s*(?:\d{4} )?(?:remaster(?:ed)?|deluxe edition|explicit version|album version|official audio|official (?:music )?video|lyrics? video)\b.*$/,
        with: ""
      )
      .trimmingCharacters(in: .whitespaces)
    return clean.isEmpty ? title : clean
  }
  var lead: String {
    let result = artist.replacing(/(?i)(?:, |; | feat\.? | ft\.? | featuring ).*$/, with: "")
    return result.isEmpty ? artist : result
  }
  static func normalized(_ s: String) -> String {
    s.folding(
      options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
      locale: Locale(identifier: "en_US_POSIX")
    ).filter { $0.isLetter || $0.isNumber }
  }
}

struct Recording: Decodable, Sendable, Identifiable {
  var id: Int
  var trackName: String
  var artistName: String
  var albumName: String?
  var duration: Double?
  var plainLyrics: String?
  var syncedLyrics: String?
  var instrumental: Bool?
  var sheet: LyricSheet {
    let lines = Line.parse(syncedLyrics ?? "")
    let plain = (plainLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    guard lines.contains(where: { !$0.words.isEmpty }) || !plain.isEmpty else {
      return .init(status: instrumental == true ? "Instrumental" : "No matching lyrics found")
    }
    return .init(lines: lines, plain: plain, credit: "LRCLIB",recordingID:id)
  }
  func score(for song: SongInfo) -> Double? {
    let candidate = SongInfo(
      title: trackName, artist: artistName, album: albumName ?? "", duration: duration ?? 0)
    guard let score=song.recordingScore(candidate),sheet.valid(for:song) else {return nil}
    return score+Double(sheet.quality)*14
  }
}

enum Catalog {
  static func get<T: Decodable>(_ type: T.Type, _ endpoint: String, _ query: [String: String])
    async throws -> T?
  {
    try Task.checkCancellation()
    var parts = URLComponents(string: endpoint)!
    parts.queryItems = query.filter { !$0.value.isEmpty }.sorted { $0.key < $1.key }.map {
      URLQueryItem(name: $0.key, value: $0.value)
    }
    parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(
      of: "+", with: "%2B")
    guard let url = parts.url else { throw URLError(.badURL) }
    var request = URLRequest(url: url, timeoutInterval: 7)
    request.setValue("Scarrlett/1.3.6 (https://github.com/SirrCartierr/Scarrlett)", forHTTPHeaderField: "User-Agent")
    let (data, response) = try await MusicNetwork.lyrics.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    if http.statusCode == 404 { return nil }
    guard http.statusCode == 200 else {throw HTTPError.code(http.statusCode)}
    guard data.count < 8_000_000 else { throw URLError(.badServerResponse) }
    return try JSONDecoder().decode(type, from: data)
  }
  static func search(_ title: String, _ artist: String) async throws -> [Recording] {
    try await get(
      [Recording].self, "https://lrclib.net/api/search",
      ["track_name": title, "artist_name": artist]) ?? []
  }
  static func lrclib(_ song: SongInfo) async -> LyricSheet {
    var best = LyricSheet(status: "No matching lyrics found")
    if song.duration > 0 && !song.album.isEmpty {
      if let match = try? await get(
        Recording.self, "https://lrclib.net/api/get",
        [
          "artist_name": song.artist, "track_name": song.title, "album_name": song.album,
          "duration": String(Int(song.duration.rounded())),
        ])
      {
        if match.score(for:song) != nil {
          best = match.sheet
          best.approximate=abs(song.duration-(match.duration ?? 0))>3.5
        }
        else if match.instrumental == true && SongInfo.normalized(match.trackName) == SongInfo.normalized(song.title) && SongInfo.normalized(match.artistName) == SongInfo.normalized(song.artist) { return .init(status:"Instrumental") }
        if best.quality >= 2 { return best }
      }
    }
    do {
      let matches = try await matches(song)
      if let alternative = matches.compactMap({ item in item.score(for: song).map { ($0, item) } })
        .max(by: { $0.0 < $1.0 })?.1,
        alternative.sheet.quality > best.quality
      {
        best = alternative.sheet
        best.approximate =
          best.quality > 1 && abs(song.duration - (alternative.duration ?? 0)) > 3.5
      }
    } catch { if best.empty { best.status = "Lyrics service unavailable" } }
    return best
  }
  struct Response: Decodable {
    struct Payload: Decodable {
      struct Submitter: Decodable {
        var displayName: String?
        var keyId: String?
      }
      var song:String?
      var artist:String?
      var album:String?
      var duration:Double?
      var lyrics: String
      var format: String
      var videoId: String
      var submitter: Submitter?
    }
    var data: Payload?
  }
  struct UnisonSearch:Decodable {
    struct Match:Decodable {let videoId:String;let duration:Double?}
    let data:[Match]
  }
  static func unison(_ song: SongInfo, id:String? = nil) async -> LyricSheet {
    let url="https://unison.betterlyrics.org/lyrics"
    var hit:Response.Payload?
    var temporary=false
    if let id,id.wholeMatch(of:/[A-Za-z0-9_-]{11}/) != nil {
      do {hit=try await get(Response.self,url,["v":id])?.data}
      catch { temporary=true }
      if hit?.videoId != id {hit=nil}
    }
    if hit == nil,!song.artist.isEmpty,!Task.isCancelled {
      var query=["song":song.bareTitle,"artist":song.primaryArtist]
      if song.duration>0 {query["duration"]=String(Int(song.duration.rounded()))}
      else {query["album"]=song.album}
      do {hit=try await get(Response.self,url,query)?.data}
      catch {temporary=true}
    }
    guard let payload=hit,payload.videoId.wholeMatch(of:/[A-Za-z0-9_-]{11}/) != nil else {
      return .init(status:temporary ? "Lyrics service unavailable":"")
    }
    let alternate=payload.videoId != id
    if alternate {
      // The detail API can omit duration. Only trust a search row for this exact video.
      var duration=payload.duration
      if duration == nil, song.duration>0 {
        do {
          let search=try await get(UnisonSearch.self,url+"/search",["q":payload.videoId,"limit":"3"])
          duration=search?.data.first(where:{$0.videoId==payload.videoId})?.duration
        } catch {return .init(status:"Lyrics service unavailable")}
      }
      guard let name=payload.song,let artist=payload.artist,let d=duration,
            song.duration>0,abs(d-song.duration)<2.1,
            song.recordingScore(.init(title:name,artist:artist,album:payload.album ?? "",duration:d)) != nil
      else {return .init()}
    }
    var result = LyricSheet()
    result.approximate=alternate
    switch payload.format.lowercased() {
    case "ttml": result.lines = TimedXML.parse(payload.lyrics)
    case "lrc": result.lines = Line.parse(payload.lyrics);result.wordFormat=true
    case "plain": result.plain = payload.lyrics
    default: return .init()
    }
    let base = URL(string: "https://unison.betterlyrics.org")!
    result.sourceURL = base.appending(path: "song").appending(component: payload.videoId)
    result.credit = "Lyrics from Unison"
    if let name = payload.submitter?.displayName, let key = payload.submitter?.keyId {
      result.author = name
      result.authorURL = base.appending(path: "curator").appending(component: key)
    }
    return result
  }
}

// Keep TTML word boundaries, including text between spans and explicit end times.
final class TimedXML: NSObject, XMLParserDelegate {
  var lines = [Line]()
  var current: Line?
  var end: Double?
  var skip = 0
  var companion = 0
  var nested = 0
  static func parse(_ text: String) -> [Line] {
    guard text.utf8.count < 2_000_000, !text.localizedCaseInsensitiveContains("<!DOCTYPE") else {
      return []
    }
    let parser = XMLParser(data: Data(text.utf8))
    let reader = TimedXML()
    parser.delegate = reader
    parser.shouldResolveExternalEntities = false
    guard parser.parse() else { return [] }
    return reader.lines.sorted { $0.time < $1.time }
  }
  static func seconds(_ s: String?) -> Double? {
    guard let s else { return nil }
    let fields = s.split(separator: ":", omittingEmptySubsequences: false)
    var t = 0.0
    for field in fields {
      guard let value = Double(field.replacing(/m?s$/, with: "")), value >= 0 else { return nil }
      t = t * 60 + value
    }
    if s.hasSuffix("ms") { t /= 1000 }
    return t.isFinite && t < 1e7 ? t : nil
  }
  private var languageStack=[String]()
  func parser(
    _ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
    qualifiedName: String?, attributes a: [String: String]
  ) {
    languageStack.append(a["xml:lang"] ?? languageStack.last ?? "")
    if skip > 0 || name == "head" || a["ttm:role"] == "x-bg" {
      skip += 1
      return
    }
    if companion > 0 { nested += 1; return }
    if current != nil, let role = a["ttm:role"], ["x-translation","x-roman","x-romanization"].contains(role) {
      companion = role == "x-translation" ? 1 : 2
      return
    }
    let time = Self.seconds(a["begin"])
    if name == "p" {
      current = Line(time: time ?? -1, words: "",language:languageStack.last ?? "")
      end = Self.seconds(a["end"])
    } else if name == "span", let time, current != nil {
      if current!.time < 0 { current!.time = time }
      current!.syllables.append(.init(time:time,text:"",end:Self.seconds(a["end"])))
    } else if name == "br" {
      append("\n")
    }
  }
  func append(_ text: String) {
    guard var line = current else { return }
    if companion == 1 { current?.translation += text; return }
    if companion == 2 { current?.pronunciation += text; return }
    line.words += text
    if let last = line.syllables.popLast() {
      line.syllables.append(.init(time: last.time, text: last.text + text,end:last.end))
    }
    current = line
  }
  func parser(_ parser: XMLParser, foundCharacters text: String) {
    if skip == 0 { append(text) }
  }
  func parser(
    _ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?
  ) {
    _=languageStack.popLast()
    if skip > 0 {
      skip -= 1
      return
    }
    if companion > 0 { if nested > 0 { nested -= 1 } else { companion = 0 }; return }
    guard name == "p", var line = current else { return }
    current = nil
    line.words = line.words.trimmingCharacters(in: .whitespacesAndNewlines)
    guard line.time >= 0, !line.words.isEmpty else { return }
    if let end, end > line.time { line.finish = end; line.syllables.append(.init(time: end, text: "")) }
    lines.append(line)
  }
}

extension Line {
  static func read(_ text: String) -> [Line] {
    text.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("<")
      ? TimedXML.parse(text) : parse(text)
  }
  // Source text ranges in UTF-16 for Core Text. Do not guess missing markers.
  struct Cue: Equatable, Sendable {
    var range:NSRange
    var start:Double
    var stop:Double?
    func fraction(_ t:Double) -> Double {
      guard t >= start else { return 0 }
      guard let stop, stop > start else { return 1 }
      return min(1,(t-start)/(stop-start))
    }
  }
  // Some providers timestamp the row before the vocalist enters.
  var vocalStart: Double {
    guard let first = syllables.first(where: { !$0.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }),
          first.time > time, first.time.isFinite, first.time < (finish ?? .infinity)
    else { return time }
    return first.time
  }
  var cues:[Cue] {
    guard !syllables.isEmpty else { return [] }
    let source = words as NSString
    var list = [Cue](), cursor = 0
    for (i,part) in syllables.enumerated() {
      let value = part.text.trimmingCharacters(in:.whitespacesAndNewlines)
      if value.isEmpty { continue }
      let match = source.range(of:value,options:.literal,range:NSRange(location:cursor,length:source.length-cursor))
      guard match.location != NSNotFound, part.time >= (list.last?.start ?? -.infinity),
            source.rangeOfComposedCharacterSequences(for:match) == match else { return [] }
      let next = i+1 < syllables.count ? syllables[i+1].time : nil
      // Preserve real vocal stops. A missing or zero-length tail used to
      // paint the entire last word on the frame it started.
      let cadence = list.last.map { part.time - $0.start } ?? 0.35
      let stop = [part.end, next, finish].compactMap { $0 }.first { $0 > part.time }
        ?? part.time + min(0.65, max(0.20, cadence))
      list.append(.init(range:match,start:part.time,stop:stop))
      cursor = NSMaxRange(match)
    }
    return list
  }
}
