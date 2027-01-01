import Foundation


extension SongInfo {
  var primaryArtist:String {
    let a=lead.replacing(/(?i)\s+(?:&|x|and|with|•)\s+.*$/,with:"")
    return a.isEmpty ? lead:a
  }
  var people:Set<String> {
    let features=title.firstMatch(of: /(?i)\b(?:feat\.?|ft\.?|featuring)\s+([^\]\)]+)/).map{String($0.1)} ?? ""
    return Set((artist+","+features).components(separatedBy:CharacterSet(charactersIn:",;•"))
      .flatMap{$0.replacing(/(?i)\s+(?:&|x|and|with|feat\.?|ft\.?|featuring)\s+/,with:",").components(separatedBy:",")}
      .map(Self.normalized).filter{!$0.isEmpty})
  }
  // Normalize only generic performance labels. Keep venue and edition details.
  var liveLookupTitle:String {
    bareTitle.replacing(/(?i)\s*(?:[-–—]|[(\[])\s*live performances?\s*[)\]]?$/,with:" (Live)")
  }
  var titleKey:String {
    Self.normalized(liveLookupTitle.replacing(/(?i)\b(?:pt|part)\.?\s*(?=\d+\b)/,with:"part"))
  }
  var albumKey:String {
    Self.normalized(album.replacing(/(?i)\s*[\(\[\-–—]\s*(?:deluxe|expanded|special edition|single|remastered)\b.*$/,with:""))
  }
  // Never drop the part number, remix or other distinguishing text.
  var searches:[(String,String)] {
    var terms=[(bareTitle,lead)]
    let main=primaryArtist
    if lead != main { terms.append((bareTitle,main)) }
    if liveLookupTitle != bareTitle { terms.append((liveLookupTitle,main)) }
    if bareTitle.contains(/(?i)\b(?:pt|part)\.?\s*\d+/) {
      for replacement in ["Pt. ","Pt ","Part "] {
        let alt=bareTitle.replacing(/(?i)\b(?:pt|part)\.?\s*(?=\d+)/,with:replacement)
        if !terms.contains(where:{$0 == (alt,main)}) { terms.append((alt,main)) }
      }
    }
    let plain=bareTitle.replacing(/[\p{P}\p{S}]+/,with:" ").replacing(/\s+/,with:" ").trimmingCharacters(in:.whitespaces)
    if !plain.isEmpty && !terms.contains(where:{$0 == (plain,main)}) { terms.append((plain,main)) }
    return Array(terms.prefix(4))
  }
  func recordingScore(_ other:SongInfo)->Double? {
    let norm=Self.normalized
    let versions = edition
    guard versions == other.edition else { return nil }
    // A single may carry the remix label on its album instead of the song.
    // Only ignore a generic suffix when both recordings identify as remixes.
    func matchKey(_ song: SongInfo) -> String {
      guard versions.contains("remix") else { return song.titleKey }
      return Self.normalized(song.liveLookupTitle.replacing(/(?i)\s*(?:[-–—]|[(\[])\s*remix\s*[)\]]?$/,with:""))
    }
    guard !titleKey.isEmpty,matchKey(self)==matchKey(other),
          !norm(artist).isEmpty,!norm(other.artist).isEmpty,
          duration.isFinite,other.duration.isFinite else { return nil }
    let albumMatch = !albumKey.isEmpty && albumKey==other.albumKey
    let sameCredits = norm(artist)==norm(other.artist) || people==other.people
    let delta=abs(duration-other.duration)
    let known=duration>0 && other.duration>0
    if known {
      guard delta <= (albumMatch ? min(7,max(3.5,duration*0.03)):3.5) else { return nil }
    } else if !sameCredits || !albumMatch { return nil }
    if !sameCredits {
      guard norm(primaryArtist)==norm(other.primaryArtist),
            people.isSubset(of:other.people) || other.people.isSubset(of:people),
            albumMatch || (known && delta<=2.5 && (people.count>1 || artist.contains(","))) else {return nil}
    }
    return (sameCredits ? 6.0:0)+(albumMatch ? 4.0:0)+(norm(title)==norm(other.title) ? 1:0)-min(delta,7)
  }
}

extension Catalog {
  struct BetterPayload:Decodable {let ttml,lyrics:String?}

  // The public service indexes releases by album. A second public lookup
  // keeps the title, artist and runtime when album labels differ.
  static func publicLyrics(_ song:SongInfo,qq:Bool) async throws -> [Line] {
    let endpoint="https://api.betterlyrics.org/"+(qq ? "qq/":"")+"getLyrics"
    var fields=["s":song.title,"a":song.artist,"al":song.album,"d":String(Int(song.duration.rounded()))]
    var generic=fields
    generic["al"]=nil
    generic["s"]=song.bareTitle
    generic["a"]=song.lead
    if song.album.isEmpty {fields["al"]=nil}
    var restricted=false
    for query in fields==generic ? [fields]:[fields,generic] {
      try Task.checkCancellation()
      do {
        guard let payload=try await get(BetterPayload.self,endpoint,query) else{continue}
        let lines=qq ? DirectLyrics.timed(payload.lyrics ?? "",qq:true):TimedXML.parse(payload.ttml ?? "")
        if !lines.isEmpty,LyricSheet(lines:lines).valid(for:song) {return lines}
      } catch HTTPError.code(401) {restricted=true}
        catch HTTPError.code(422) {continue}
    }
    if restricted {throw HTTPError.code(401)}
    return []
  }
  static func better(_ song:SongInfo) async ->LyricSheet {
    guard !song.title.isEmpty,!song.artist.isEmpty,
          song.duration>0,song.duration<86400 else { return .init() }
    do {
      let lines=try await publicLyrics(song,qq:false)
      guard !lines.isEmpty else { return .init() }
      return .init(lines:lines,credit:"Better Lyrics",sourceURL:URL(string:"https://betterlyrics.org"))
    } catch HTTPError.code(401),HTTPError.code(403) {return .init(status:"Access restricted")}
      catch HTTPError.code(422) {
      return .init(status:"Better Lyrics cache miss")
    } catch { return .init(status:"Lyrics service unavailable") }
  }
  enum HTTPError:Error { case code(Int) }
  // Share the exact same title variants between Find Lyrics and automatic matching.
  static func matches(_ song:SongInfo,manual:Bool=false) async throws ->[Recording] {
    var results=[Recording](),seen=Set<Int>()
    let queries=manual ? [(song.title,song.artist)]+song.searches.filter{$0 != (song.title,song.artist)}:song.searches
    for (name,artist) in queries where !name.isEmpty {
      try Task.checkCancellation()
      do {
        let rows=try await search(name,artist)
        for row in rows where seen.insert(row.id).inserted { results.append(row) }
        if rows.contains(where:{$0.score(for:song) != nil && $0.sheet.quality>=2}) {break}
        if manual && !rows.isEmpty { break }
      } catch {
        if results.isEmpty {throw error}
        break
      }
    }
    return results
  }
}

// Metadata-only lyric adapters. Each returns its own provenance and timing.
enum DirectLyrics {
  struct BiniResults:Decodable {
    struct Hit:Decodable {let title,artist,isrc:String;let duration:Double?;let album:String?}
    let hits:[Hit]
  }
  struct Document:Decodable {let source:String?;let title,artist,album:String?;let duration:Double?}
  static func bini(_ song:SongInfo) async throws -> LyricSheet {
    let fields=["track":song.bareTitle,"artist":song.primaryArtist,"duration":String(Int(song.duration.rounded()))]
    guard let matches=try await Catalog.get(BiniResults.self,"https://lrc.red/match.json",fields) else{return .init()}
    for hit in matches.hits.prefix(6) {
      guard hit.isrc.wholeMatch(of:/[a-zA-Z0-9]{12}/) != nil,
            song.recordingScore(.init(title:hit.title,artist:hit.artist,album:hit.album ?? "",duration:hit.duration ?? 0)) != nil else {continue}
      guard let doc=try await Catalog.get(Document.self,"https://lrc.red/s/"+hit.isrc+".song.json",[:]),
            let xml=doc.source,
            song.recordingScore(.init(title:doc.title ?? hit.title,artist:doc.artist ?? hit.artist,album:doc.album ?? "",duration:doc.duration ?? 0)) != nil else {continue}
      var result=LyricSheet(lines:TimedXML.parse(xml),credit:"BiniLyrics",sourceURL:URL(string:"https://lrc.red"))
      result.sourceVariant=(result.quality==3 ? LyricSource.BinimumRich:.BinimumSynced).rawValue
      if result.valid(for:song) {return result}
      break
    }
    return .init()
  }

  struct KugouResults:Decodable {
    struct Hit:Decodable {let id,song,singer,accesskey:String;let duration:Double}
    let candidates:[Hit]?
  }
  struct Download:Decodable {let content:String?;let fmt:String?}
  static func kugou(_ song:SongInfo) async throws ->LyricSheet {
    let root="https://krcs.kugou.com/"
    let fields=["keyword":song.primaryArtist+" - "+song.bareTitle,"client":"mobi","ver":"1","man":"yes"]
    let matches=try await Catalog.get(KugouResults.self,root+"search",fields)
    let scored=(matches?.candidates ?? []).compactMap { hit -> (Double,KugouResults.Hit)? in
      guard let score=song.recordingScore(.init(title:hit.song,artist:hit.singer,album:"",duration:hit.duration/1000)) else{return nil}
      return (score,hit)
    }
    guard let hit=scored.max(by:{$0.0<$1.0})?.1 else{return .init()}
    let params=["ver":"1","client":"pc","id":hit.id,"accesskey":hit.accesskey,"fmt":"lrc"]
    guard let file=try await Catalog.get(Download.self,root+"download",params),file.fmt=="lrc",
          let content=file.content,let bytes=Data(base64Encoded:content,options:.ignoreUnknownCharacters),
          let text=String(data:bytes,encoding:.utf8) else{return .init()}
    return .init(lines:Line.parse(text),credit:"KuGou (Legato)",sourceVariant:LyricSource.LegatoSynced.rawValue)
  }

  static func qq(_ song:SongInfo) async throws ->LyricSheet {
    let lines=try await Catalog.publicLyrics(song,qq:true)
    return .init(lines:lines,credit:"QQ Music (Portato)",sourceVariant:LyricSource.PortatoRich.rawValue)
  }

  // QRC places each cue after the word. YRC puts it before the word.
  static func timed(_ input:String,qq:Bool)->[Line] {
    guard input.utf8.count<2_000_000 else{return []}
    let text=input.replacingOccurrences(of:"&amp;",with:"&").replacingOccurrences(of:"&quot;",with:"\"").replacingOccurrences(of:"&apos;",with:"'")
    let headers=text.matches(of:/\[([0-9]{1,9}),([0-9]{1,9})\]/)
    guard headers.count<5000 else{return []}
    var result=[Line]()
    for (i,header) in headers.enumerated() {
      let start=Double(header.1)!/1000, duration=Double(header.2)!/1000
      let end=i+1<headers.count ? headers[i+1].range.lowerBound:text.endIndex
      let row=text[header.range.upperBound..<end]
      let marks=row.matches(of:/\(([0-9]{1,9}),([0-9]{1,9})(?:,[0-9]+)?\)/)
      var cues=[Line.Word]()
      for (j,mark) in marks.enumerated() {
        let left=qq ? (j==0 ? row.startIndex:marks[j-1].range.upperBound):mark.range.upperBound
        let right=qq ? mark.range.lowerBound:(j+1<marks.count ? marks[j+1].range.lowerBound:row.endIndex)
        let word=String(row[left..<right]).trimmingCharacters(in:.newlines)
        let t=Double(mark.1)!/1000, d=Double(mark.2)!/1000
        guard !word.isEmpty,t>=start-0.5,t<=start+duration+0.5,d<=duration+0.5 else{continue}
        cues.append(.init(time:t,text:word,end:t+d))
      }
      let line=Line(time:start,words:cues.map(\.text).joined(),syllables:cues,finish:start+duration)
      if !line.cues.isEmpty {result.append(line)}
    }
    return result
  }

  struct NetResults:Decodable {
    struct Artist:Decodable {let name:String}
    struct Song:Decodable {let id:Int64;let name:String;let ar:[Artist];let dt:Double}
    struct Hits:Decodable {let songs:[Song]?}
    let result:Hits?
  }
  struct NetText:Decodable {
    struct Part:Decodable {let lyric:String?}
    let lrc,yrc,tlyric,romalrc:Part?
  }
  static func netease(_ song:SongInfo,order:LyricOrder) async throws -> LyricSheet {
    let fields=["s":song.bareTitle+" "+song.primaryArtist,"type":"1","limit":"10"]
    let matches=try await Catalog.get(NetResults.self,"https://music.163.com/api/cloudsearch/pc",fields)
    let scored=(matches?.result?.songs ?? []).compactMap { hit -> (Double,Int64)? in
      let candidate=SongInfo(title:hit.name,artist:hit.ar.map(\.name).joined(separator:", "),album:"",duration:hit.dt/1000)
      guard let score=song.recordingScore(candidate) else{return nil}
      return (score,hit.id)
    }
    var best=LyricSheet()
    for (_,id) in scored.sorted(by:{$0.0>$1.0}).prefix(3) {
      try Task.checkCancellation()
      let params=["id":String(id),"lv":"-1","tv":"-1","rv":"-1","yv":"-1"]
      guard let text=try await Catalog.get(NetText.self,"https://music.163.com/api/song/lyric/v1",params) else{continue}
      let candidate=netSheet(text,order:order)
      if candidate.valid(for:song), order.rank(candidate)>order.rank(best) {best=candidate}
      if best.sourceVariant==order.active.first(where:{$0.provider=="netease"})?.rawValue {break}
    }
    return best
  }
  static func netSheet(_ text:NetText,order:LyricOrder)->LyricSheet {
    let original=text.lrc?.lyric ?? ""
    let roman=Line.parse(text.romalrc?.lyric ?? ""), translations=Line.parse(text.tlyric?.lyric ?? "")
    for variant in order.active where variant.provider=="netease" {
      var result=LyricSheet(credit:variant.title,sourceVariant:variant.rawValue)
      switch variant {
      case .NeteaseWord:result.lines=timed(text.yrc?.lyric ?? "",qq:false)
      case .NeteaseSynced:result.lines=Line.parse(original)
      default:
        let rows=Line.parse(original)
        result.plain=rows.isEmpty ? original:rows.map(\.words).joined(separator:"\n")
      }
      guard !result.empty,variant != .NeteaseWord || result.quality==3 else{continue}
      for i in result.lines.indices {
        let time=result.lines[i].time
        if let tr=translations.first(where:{abs($0.time-time)<0.12}) {
          result.lines[i].translation=tr.words
          result.lines[i].translations=["zh":tr.words]
        }
        result.lines[i].pronunciation=roman.first(where:{abs($0.time-time)<0.12})?.words ?? ""
      }
      return result
    }
    return .init()
  }

  static func original(_ song:SongInfo)->SongInfo? {
    guard let marker=song.bareTitle.firstMatch(of:/(?i)\s*(?:[-–—]|\(|\[)\s*(sped[ -]?up|slowed(?: down)?)(?:\s*(?:version|\+\s*reverb))?\s*[\])]?$/) else{return nil}
    var cleaned=song
    cleaned.title=String(song.bareTitle[..<marker.range.lowerBound]).trimmingCharacters(in:.whitespaces)
    return cleaned.title.isEmpty ? nil:cleaned
  }
  static func retimed(_ song:SongInfo,rows:[Recording])->LyricSheet {
    guard let base=original(song) else{return .init()}
    let faster=song.title.lowercased().contains("sped")
    let hits=rows.compactMap { record -> (Double,Recording)? in
      guard let duration=record.duration,duration>0,record.syncedLyrics != nil else{return nil}
      let ratio=song.duration/duration
      guard (faster ? 0.7...0.98:1.02...1.45).contains(ratio) else{return nil}
      var expected=base
      expected.duration=duration
      guard let score=record.score(for:expected) else{return nil}
      return (score,record)
    }
    guard let hit=hits.max(by:{$0.0<$1.0})?.1,let duration=hit.duration else{return .init()}
    let factor=song.duration/duration
    var result=hit.sheet
    result.credit="Timed from the original · LRCLIB"
    result.approximate=true
    result.sourceVariant=LyricSource.OriginalRetimed.rawValue
    result.lines=result.lines.map { original in
      var line=original
      line.time *= factor
      line.finish=original.finish.map{$0*factor}
      line.syllables=original.syllables.map{.init(time:$0.time*factor,text:$0.text,end:$0.end.map{$0*factor})}
      return line
    }
    return result
  }

  static func load(_ source:String,song:SongInfo,order:LyricOrder) async ->LyricSheet {
    do {
      switch source {
      case "bini":return try await bini(song)
      case "qq":return try await qq(song)
      case "kugou":return try await kugou(song)
      case "netease":return try await netease(song,order:order)
      case "retimed":
        guard let base=original(song) else{return .init()}
        return retimed(song,rows:try await Catalog.search(base.title,base.primaryArtist))
      default:return .init()
      }
    } catch Catalog.HTTPError.code(401), Catalog.HTTPError.code(403) {return .init(status:"Access restricted")}
      catch {return .init(status:"Lyrics service unavailable")}
  }
}

// Only a deliberate selection is saved here. Disk work is serialized with
// reads so a quick skip and return can't resurrect a superseded selection.
struct LyricChoices:Sendable {
  var directory=URL.applicationSupportDirectory.appending(path:"Scarrlett/Matches")
  private static let io=DispatchQueue(label:"Scarrlett.lyricChoices",qos:.utility)
  private func file(_ id:String)->URL {
    directory.appending(component:id+".json")
  }
  func save(_ sheet:LyricSheet?,id:String) {
    guard id.wholeMatch(of:/[A-Za-z0-9_-]{11}/) != nil else {return}
    Self.io.async {
      let url=file(id)
      guard let sheet else {try? FileManager.default.removeItem(at:url);return}
      guard let data=try? JSONEncoder().encode(sheet),data.count<2_000_000 else {return}
      try? FileManager.default.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
      try? data.write(to:url,options:.atomic)
    }
  }
  func read(_ id:String,song:SongInfo)->LyricSheet? {
    guard id.wholeMatch(of:/[A-Za-z0-9_-]{11}/) != nil else {return nil}
    return Self.io.sync {
      guard let data=try? Data(contentsOf:file(id)),data.count<2_000_000,
            let sheet=try? JSONDecoder().decode(LyricSheet.self,from:data),sheet.valid(for:song)
      else {return nil}
      return sheet
    }
  }
}

// Stable IDs are also the names stored by the local ytm-rs cache.
enum LyricSource:String,CaseIterable,Sendable {
  case BLyricsRich, UnisonRich, BinimumRich, UnisonWord, PortatoRich, NeteaseWord
  case BLyricsSynced, UnisonSynced, BinimumSynced, LrclibSynced, LegatoSynced
  case NeteaseSynced, OriginalRetimed, YoutubeSynced, UnisonPlain, LrclibPlain, NeteasePlain, YoutubePlain

  var provider:String {
    switch self {
    case .BLyricsRich,.BLyricsSynced: "better"
    case .UnisonRich,.UnisonWord,.UnisonSynced,.UnisonPlain: "unison"
    case .LrclibSynced,.LrclibPlain: "lrclib"
    case .YoutubeSynced,.YoutubePlain: "music"
    case .BinimumRich,.BinimumSynced:"bini"
    case .PortatoRich:"qq"
    case .LegatoSynced:"kugou"
    case .NeteaseWord,.NeteaseSynced,.NeteasePlain:"netease"
    case .OriginalRetimed:"retimed"
    }
  }
  var title:String {
    switch self {
    case .BLyricsRich,.BLyricsSynced: "Better Lyrics"
    case .UnisonRich,.UnisonWord,.UnisonSynced,.UnisonPlain: "Unison"
    case .BinimumRich,.BinimumSynced: "BiniLyrics"
    case .LrclibSynced,.LrclibPlain: "LRCLIB"
    case .YoutubeSynced,.YoutubePlain: "YouTube Music"
    case .PortatoRich: "QQ Music (Portato)"
    case .LegatoSynced: "KuGou (Legato)"
    case .OriginalRetimed: "Timed from the original"
    default: "NetEase Cloud Music"
    }
  }
  var timing:String {
    switch self {
    case .BLyricsRich,.UnisonRich,.BinimumRich: "Syllable synced"
    case .UnisonWord,.PortatoRich,.NeteaseWord: "Word synced"
    default: rawValue.hasSuffix("Plain") ? "Not synced":"Line synced"
    }
  }
  static func identify(_ sheet:LyricSheet)->Self? {
    if let code=sheet.sourceVariant,let variant=Self(rawValue:code){return variant}
    switch sheet.credit {
    case "Better Lyrics": return sheet.quality==3 ? .BLyricsRich:.BLyricsSynced
    case "Lyrics from Unison":
      if sheet.quality==3 {return sheet.wordFormat==true ? .UnisonWord:.UnisonRich}
      return sheet.quality==2 ? .UnisonSynced:.UnisonPlain
    case "LRCLIB":return sheet.lines.isEmpty ? .LrclibPlain:.LrclibSynced
    case "YouTube Music":return sheet.lines.isEmpty ? .YoutubePlain:.YoutubeSynced
    default:return nil
    }
  }
}

struct LyricOrder:Codable,Equatable,Sendable {
  var ids=LyricSource.allCases.map(\.rawValue)
  var disabled=Set(LyricSource.allCases.filter{$0.rawValue.hasPrefix("Netease")}.map(\.rawValue))
  var ordered:[LyricSource] {
    var seen=Set<LyricSource>()
    return (ids.compactMap(LyricSource.init(rawValue:))+LyricSource.allCases).filter{seen.insert($0).inserted}
  }
  var active:[LyricSource] {ordered.filter{!disabled.contains($0.rawValue)}}
  func enabled(_ source:LyricSource)->Bool {!disabled.contains(source.rawValue)}
  mutating func move(_ source:LyricSource,_ delta:Int){
    var rows=ordered
    guard let i=rows.firstIndex(of:source),rows.indices.contains(i+delta) else{return}
    rows.swapAt(i,i+delta)
    ids=rows.map(\.rawValue)
  }
  func rank(_ sheet:LyricSheet)->Int {
    guard let variant=LyricSource.identify(sheet) else{return sheet.empty ? 0:sheet.priority}
    guard let i=active.firstIndex(of:variant) else{return -1}
    return (sheet.approximate ? 1:100)+(LyricSource.allCases.count-i)
  }
}
