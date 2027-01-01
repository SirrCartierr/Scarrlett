import Foundation
import CryptoKit

enum MusicLyrics {
  typealias Object = MusicRows.Obj
  private static func page(_ endpoint:String, _ fields:[String:String]) async throws -> Object {
    var body:[String:Any] = fields
    body["context"] = ["client":["clientName":"WEB_REMIX","clientVersion":"1.20261210.01.00","hl":"en","gl":"MY"]]
    var req = URLRequest(url:URL(string:"https://music.youtube.com/youtubei/v1/"+endpoint+"?prettyPrint=false")!, timeoutInterval:6)
    req.httpMethod = "POST"
    req.setValue("application/json",forHTTPHeaderField:"Content-Type")
    req.httpBody = try JSONSerialization.data(withJSONObject:body)
    let (data,response) = try await MusicNetwork.lyrics.data(for:req)
    guard (response as? HTTPURLResponse)?.statusCode == 200, data.count < 6_000_000,
          let root = try JSONSerialization.jsonObject(with:data) as? Object else { throw URLError(.badServerResponse) }
    return root
  }
  static func decode(_ root:Object) -> LyricSheet {
    let contents = root["contents"]
    if let timed = MusicRows.at(contents,"elementRenderer","newElement","type","componentType","model","timedLyricsModel","lyricsData","timedLyricsData") as? [Object] {
      let lines:[Line] = timed.compactMap { row in
        guard let text = row["lyricLine"] as? String,
          let raw = MusicRows.at(row,"cueRange","startTimeMilliseconds"),
          let ms = Double(String(describing:raw)), ms.isFinite, ms >= 0 else { return nil }
        return Line(time:ms/1000,words:text)
      }
      if !lines.isEmpty { return .init(lines:lines,credit:"YouTube Music") }
    }
    let blocks = MusicRows.at(contents,"sectionListRenderer","contents") as? [Object] ?? []
    let text = blocks.map { MusicRows.label(MusicRows.at($0,"musicDescriptionShelfRenderer","description")) }
      .joined(separator:"\n").trimmingCharacters(in:.whitespacesAndNewlines)
    guard !text.isEmpty else { return .init() }
    return .init(plain:text,credit:"YouTube Music")
  }
  static func fetch(_ id:String) async -> LyricSheet {
    do {
      let next = try await page("next",["videoId":id])
      let tabs = MusicRows.at(next,"contents","singleColumnMusicWatchNextResultsRenderer","tabbedRenderer","watchNextTabbedResultsRenderer","tabs") as? [Object] ?? []
      guard let key = tabs.compactMap({ MusicRows.at($0,"tabRenderer","endpoint","browseEndpoint","browseId") as? String }).first(where:{$0.hasPrefix("MPLY")}) else { return .init() }
      try Task.checkCancellation()
      return decode(try await page("browse",["browseId":key]))
    } catch { return .init(status:"Lyrics service unavailable") }
  }
}

extension LyricSheet {
  // Only correct a catalog clock when the video supplies corroborating timed lines.
  func aligned(to reference:LyricSheet?) -> LyricSheet {
    guard quality == 3, let reference, reference.credit == "YouTube Music",
          credit != reference.credit, reference.lines.count >= 6 else { return self }
    let target = reference.lines
    let groups = Dictionary(grouping:target, by:{ SongInfo.normalized($0.words) })
    var anchors = [(Double, Double)]()
    for line in lines {
      let key = SongInfo.normalized(line.words)
      guard key.count >= 5, let matches=groups[key], matches.count == 1,
            let match=matches.first, abs(match.time-line.time)<12,
            match.time > (anchors.last?.1 ?? -1), line.time > (anchors.last?.0 ?? -1) else {continue}
      anchors.append((line.time,match.time))
    }
    guard anchors.count >= 6, let first=anchors.first, let last=anchors.last,
          last.0-first.0 >= 30 else {return self}
    let offsets=anchors.map{$0.1-$0.0}.sorted()
    let shift=offsets[offsets.count/2]
    let slopes=anchors.compactMap { point -> Double? in
      guard point.0-first.0 > 20 else {return nil}
      return (point.1-first.1)/(point.0-first.0)
    }.sorted()
    let rate=slopes[slopes.count/2]
    let scale = abs(rate-1) <= 0.03 && abs(rate-1)*(last.0-first.0)>0.6 ? rate:1
    let residuals=anchors.map{$0.1-scale*$0.0}.sorted()
    let bias=scale == 1 ? shift:residuals[residuals.count/2]
    guard (abs(bias)>0.35 || scale != 1),
          residuals.filter({abs($0-bias)<0.32}).count*5 >= anchors.count*4 else {return self}
    func mapTime(_ t:Double)->Double { t*scale+bias }
    func adjust(_ word:Line.Word)->Line.Word {
      .init(time:mapTime(word.time),text:word.text,end:word.end.map(mapTime))
    }
    var result=self
    result.lines=lines.map { line in
      var copy=line
      copy.time=mapTime(line.time)
      copy.finish=line.finish.map(mapTime)
      copy.syllables=line.syllables.map(adjust)
      copy.romanCues=line.romanCues?.map(adjust)
      return copy
    }
    return result
  }

  static let missing = "Lyrics unavailable for this track"
  static let temporary = "Lyrics temporarily unavailable"
  static let loading = "Looking for lyrics…"
  var priority:Int {
    guard !empty else {return 0}
    let exact=credit=="YouTube Music" || credit=="Lyrics from Unison"
    let companion=lines.contains{!$0.translation.isEmpty || !$0.pronunciation.isEmpty}
    let completeness=lines.isEmpty ? plain.count:lines.reduce(0){$0+$1.words.count}
    let sparse=completeness<40 && !exact
    let rank=quality*100 + (exact ? 16:0) + (companion ? 8:0) + min(7,completeness/120)
    return max(1,rank - (approximate ? 110:0) - (sparse ? 46:0))
  }
  func valid(for info:SongInfo) -> Bool {
    guard !empty, plain.utf8.count < 400_000, lines.count < 5000 else { return false }
    if lines.isEmpty { return !plain.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
    guard lines.contains(where:{ !$0.words.isEmpty }) else { return false }
    var last = -Double.infinity
    for line in lines {
      guard line.time.isFinite, line.time >= last, line.time > -60, line.words.utf8.count < 16_384,
            info.duration <= 0 || line.time < info.duration + 5 else { return false }
      last = line.time
    }
    return true
  }
}

// One request per recording and provider selection. The current player and
// queued listeners share the partial results. A superseded request may never
// finish into the next generation of the same recording.
actor LyricDepot {
  static let shared = LyricDepot()
  struct Result: Sendable {
    var sheets:[LyricSheet] = []
    var failure = ""
    var reports=[String:String]()
    var cached = false
    var refreshing = false
    var order:LyricOrder?
    var best:LyricSheet { sheets.max { (order?.rank($0) ?? $0.priority) < (order?.rank($1) ?? $1.priority) } ?? .init(status:failure) }
  }
  private typealias Sink = AsyncStream<Result>.Continuation
  private struct Flight {
    var generation:UUID
    var sinks:[UUID:Sink]
    var latest = Result()
    var task:Task<Void,Never>?
  }
  private struct Entry:Codable {
    let key:String
    let date:Date
    let sheet:LyricSheet
  }
  private var active = [String:Flight]()
  private var completed = [String:(Date,Result)]()
  let directory:URL
  typealias Provider = @Sendable (String,SongInfo,String) async -> LyricSheet
  let builtin:Bool
  let provider:Provider
  init(directory:URL = URL.cachesDirectory.appending(path:"Scarrlett/Lyrics-v2"),provider:Provider? = nil) {
    builtin=provider==nil
    self.directory = directory
    self.provider = provider ?? { source,song,id in
      switch source {
      case "music": await MusicLyrics.fetch(id)
      case "unison": await Catalog.unison(song,id:id)
      case "better": await Catalog.better(song)
      default: await Catalog.lrclib(song)
      }
    }
  }
  private func cacheURL(_ key:String) -> URL {
    directory.appending(path:SHA256.hash(data:Data(key.utf8)).map{String(format:"%02x",$0)}.joined()+".json")
  }
  private func cached(_ key:String, song:SongInfo) -> Result? {
    if let (date,hit) = completed[key], Date().timeIntervalSince(date) < (hit.sheets.isEmpty ? 45:1800),
       hit.sheets.allSatisfy({$0.valid(for:song)}) {
      var copy=hit; copy.cached = true; return copy
    }
    let url = cacheURL(key)
    guard FileManager.default.fileExists(atPath:url.path) else { return nil }
    guard let bytes = try? Data(contentsOf:url,options:.mappedIfSafe), bytes.count < 2_000_000,
          let entry = try? JSONDecoder().decode(Entry.self,from:bytes), entry.key == key,
          (0..<86400).contains(Date().timeIntervalSince(entry.date)),
          ["LRCLIB","Lyrics from Unison","Better Lyrics"].contains(entry.sheet.credit),
          entry.sheet.valid(for:song) else {
      try? FileManager.default.removeItem(at:url); return nil
    }
    return Result(sheets:[entry.sheet],cached:true,refreshing:entry.sheet.quality==1 || Date().timeIntervalSince(entry.date)>1800)
  }
  private func save(_ result:Result,key:String) {
    guard result.failure != LyricSheet.temporary else { return }
    if completed.count >= 48, let old = completed.min(by:{$0.value.0 < $1.value.0})?.key { completed[old] = nil }
    completed[key] = (Date(),result)
    let best = result.best
    guard ["LRCLIB","Lyrics from Unison","Better Lyrics"].contains(best.credit),
          !best.empty,!best.approximate else {return}
    let entry = Entry(key:key,date:Date(),sheet:best)
    guard let data = try? JSONEncoder().encode(entry), data.count < 2_000_000 else { return }
    let manager = FileManager.default
    try? manager.createDirectory(at:directory,withIntermediateDirectories:true)
    try? data.write(to:cacheURL(key),options:.atomic)
    if let all = try? manager.contentsOfDirectory(at:directory,includingPropertiesForKeys:[.contentModificationDateKey]), all.count > 100 {
      let files = all.filter{$0.pathExtension == "json"}.sorted { a,b in
        let dates:Set<URLResourceKey> = [.contentModificationDateKey]
        return ((try? a.resourceValues(forKeys:dates).contentModificationDate) ?? .distantPast) < ((try? b.resourceValues(forKeys:dates).contentModificationDate) ?? .distantPast)
      }
      for old in files.dropLast(90) { try? manager.removeItem(at:old) }
    }
  }

  func listen(_ song:SongInfo,id:String,unison:Bool,force:Bool=false,better:Bool=false,order:LyricOrder?=nil) -> AsyncStream<Result> {
    let preferences=order.map{"|131:"+$0.active.map(\.rawValue).joined(separator:",")} ?? ""
    let remix = song.edition.contains("remix")
    let key = (remix ? "remix-v2|" : "") + id + "|" + song.key + (unison ? "|u" : "|l") + (better ? "|b":"") + "|direct133" + preferences
    let (stream,sink) = AsyncStream<Result>.makeStream(bufferingPolicy:.bufferingNewest(2))
    var seed=Result(order:order)
    if !force, var hit=cached(key,song:song) {
      hit.order=order
      sink.yield(hit)
      if !hit.refreshing {sink.finish();return stream}
      seed=hit
    }
    let token = UUID()
    sink.onTermination = { [weak self] _ in Task { await self?.detach(token,key:key) } }
    if var flight = active[key] {
      flight.sinks[token]=sink
      active[key]=flight
      if !flight.latest.sheets.isEmpty { sink.yield(flight.latest) }
      return stream
    }
    let generation=UUID()
    active[key] = Flight(generation:generation,sinks:[token:sink],latest:seed)
    let work = Task { [provider] in
      var sources=["music"]

      if unison {sources.append("unison")}
      if !song.artist.isEmpty && !song.title.isEmpty {
        if song.duration>0 || !song.album.isEmpty {sources.append("lrclib")}
        if better && song.duration>0 {sources.append("better")}
      }
      let extra=["bini","netease","kugou","qq","retimed"]
      if builtin,order != nil,!song.artist.isEmpty,!song.title.isEmpty,(0.1..<86400).contains(song.duration) {
        sources.append(contentsOf:extra.filter{ $0 != "retimed" || DirectLyrics.original(song) != nil })
      }
      if let order {
        sources.removeAll { source in !order.active.contains(where:{$0.provider==source}) }
      }
      // These endpoints return timing data without identifying the recording.
      // Duration alone cannot distinguish a remix from the studio cut.
      if remix { sources.removeAll { $0 == "qq" || $0 == "better" } }
      await withTaskGroup(of:(String,LyricSheet).self) { group in
        for source in sources {
          group.addTask {
            if extra.contains(source),let order {
              return (source,await DirectLyrics.load(source,song:song,order:order))
            }
            var sheet = await provider(source,song,id)
            if sheet.status == "Lyrics service unavailable", !Task.isCancelled {
              try? await Task.sleep(for:.milliseconds(600))
              if !Task.isCancelled { sheet = await provider(source,song,id) }
            }
            return (source,sheet)
          }
        }
        var result = seed, restricted = false, transient = false, instrumental = false
        result.order=order
        var refreshed=Set<String>()
        for await (source,raw) in group {
          var sheet=raw
          if let order, sheet.credit=="LRCLIB", !sheet.plain.isEmpty, !sheet.lines.isEmpty,
             let plain=order.active.firstIndex(of:.LrclibPlain),
             plain < (order.active.firstIndex(of:.LrclibSynced) ?? Int.max) {
            sheet.lines=[]
          }
          let variant=LyricSource.identify(sheet)
          if sheet.status=="Access restricted" {
            result.reports[source]="Access restricted"
          } else if !sheet.valid(for:song) {
            result.reports[source]=sheet.status=="Lyrics service unavailable" ? "Service unavailable":"No match"
          } else if let variant,order?.enabled(variant)==false {
            result.reports[source]="Format disabled"
          } else {
            result.reports[source]=variant?.timing ?? sheet.timingLabel
          }
          guard !Task.isCancelled, active[key]?.generation == generation else { return }
          if sheet.status == "Instrumental" { instrumental = true }
          if sheet.status == "Access restricted" { restricted = true }
          if sheet.status == "Lyrics service unavailable" { transient = true }
          guard (order?.rank(sheet) ?? 0)>=0,sheet.valid(for:song) else { continue }
          if let i=result.sheets.firstIndex(where:{$0.credit==sheet.credit}) {
            if sheet.priority<result.sheets[i].priority { continue }
            result.sheets[i]=sheet
          } else {result.sheets.append(sheet)}
          refreshed.insert(sheet.credit)
          result.cached = !refreshed.contains(result.best.credit)
          result.refreshing=true
          active[key]?.latest = result
          for s in active[key]!.sinks.values { s.yield(result) }
        }
        guard !Task.isCancelled, active[key]?.generation == generation,let flight = active.removeValue(forKey:key) else { return }
        if result.sheets.isEmpty {
          // A refusal from one provider does not describe the entire recording.
          let allRestricted = !sources.isEmpty && sources.allSatisfy { result.reports[$0] == "Access restricted" }
          result.failure = instrumental ? "Instrumental" : transient ? LyricSheet.temporary :
            allRestricted ? "Enabled lyrics services denied access" : LyricSheet.missing
        }
        result.refreshing=false
        // A failed refresh must never extend a stale disk entry or suppress a retry.
        // An unrelated lower-ranked response cannot renew the original
        // timestamp of a cached winner that the provider did not confirm.
        if !result.cached && (!restricted || !result.sheets.isEmpty) && (!transient || result.best.quality>=2) {
          save(result,key:key)
        }
        for s in flight.sinks.values { s.yield(result);s.finish() }
      }
    }
    active[key]?.task = work
    return stream
  }
  private func detach(_ token:UUID,key:String) {
    active[key]?.sinks[token]=nil
    if active[key]?.sinks.isEmpty == true { active.removeValue(forKey:key)?.task?.cancel() }
  }
}

