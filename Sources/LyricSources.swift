import Foundation
import zlib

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
  var titleKey:String {
    Self.normalized(bareTitle.replacing(/(?i)\b(?:pt|part)\.?\s*(?=\d+\b)/,with:"part"))
  }
  var albumKey:String {
    Self.normalized(album.replacing(/(?i)\s*[\(\[\-–—]\s*(?:deluxe|expanded|special edition|single|remastered)\b.*$/,with:""))
  }
  // Never drop the part number, remix or other distinguishing text.
  var searches:[(String,String)] {
    var terms=[(bareTitle,lead)]
    let main=primaryArtist
    if lead != main { terms.append((bareTitle,main)) }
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
    guard !titleKey.isEmpty,titleKey==other.titleKey,edition==other.edition,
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
  struct BetterPayload:Decodable { let ttml:String? }
  static func better(_ song:SongInfo) async ->LyricSheet {
    guard !song.title.isEmpty,!song.artist.isEmpty,!song.album.isEmpty,
          song.duration>0,song.duration<86400 else { return .init() }
    do {
      let query=["s":song.title,"a":song.artist,"al":song.album,"d":String(Int(song.duration.rounded()))]
      guard let text=try await get(BetterPayload.self,"https://api.betterlyrics.org/getLyrics",query)?.ttml,
            !text.isEmpty else { return .init() }
      let lines=TimedXML.parse(text)
      guard !lines.isEmpty else { return .init() }
      return .init(lines:lines,credit:"Better Lyrics",sourceURL:URL(string:"https://better-lyrics.boidu.dev"))
    } catch HTTPError.code(401),HTTPError.code(403),HTTPError.code(422) {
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

// Read only the file named by the current public recording ID. No enumeration,
// application accounts, proxy tokens, or dependencies on a running ytm-rs.
enum LocalLyrics {
  static let root=URL.applicationSupportDirectory.appending(path:"ytm-rs/lyrics_cache")
  private struct File:Decodable {
    let version:Int,video_id:String,set:Collection
    struct Collection:Decodable { let sources:[Source] }
    struct Source:Decodable { let provider:String,lines:[Row];let language:String?;let unison:Credit? }
    struct Credit:Decodable {let video_id:String;let submitter:[String]?}
    struct Row:Decodable {
      let start:Double,dur:Double,text:String
      let parts:[Part]?
      let timed_roman:[Part]?
      let translations:[[String]]?
      let romanization:String?
      let instrumental:Bool?
    }
    struct Part:Decodable {let start:Double,dur:Double,text:String}
  }
  private static func expand(_ bytes:Data)->Data? {
    guard !bytes.isEmpty,bytes.count<=1_000_000 else {return nil}
    var z=z_stream()
    guard inflateInit2_(&z,31,ZLIB_VERSION,Int32(MemoryLayout<z_stream>.size))==Z_OK else {return nil}
    defer {inflateEnd(&z)}
    return bytes.withUnsafeBytes { input -> Data? in
      z.next_in=UnsafeMutablePointer(mutating:input.bindMemory(to:Bytef.self).baseAddress)
      z.avail_in=uInt(input.count)
      var raw=Data(count:4_000_000)
      let status=raw.withUnsafeMutableBytes { output ->Int32 in
        z.next_out=output.bindMemory(to:Bytef.self).baseAddress
        z.avail_out=uInt(output.count)
        return inflate(&z,Z_FINISH)
      }
      guard status==Z_STREAM_END else {return nil}
      raw.count=Int(z.total_out)
      return raw
    }
  }
  static func read(id:String,song:SongInfo,folder:URL=root,order:LyricOrder?=nil)->LyricSheet {
    guard id.wholeMatch(of:/[a-zA-Z0-9_-]{11}/) != nil else {return .init()}
    var best=LyricSheet()
    for suffix in ["0","1"] {
      let file=folder.appending(component:"\(id)-\(suffix).json.gz")
      guard let meta=try? file.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey]),
            meta.isRegularFile==true,meta.isSymbolicLink != true,(meta.fileSize ?? Int.max)<1_000_000,
            let packed=try? Data(contentsOf:file),let data=expand(packed),
            let decoded=try? JSONDecoder().decode(File.self,from:data),
            [1,2].contains(decoded.version),decoded.video_id==id else {continue}
      for source in decoded.set.sources.prefix(32) where !source.lines.isEmpty {
        if source.provider.hasPrefix("Unison"),source.unison?.video_id != id {continue}
        let credit=source.provider.hasPrefix("Binimum") ? "BiniLyrics" :
          source.provider.hasPrefix("BLyrics") ? "Better Lyrics":String(source.provider.prefix(38))
        let timed=LyricSource(rawValue:source.provider).map{!$0.rawValue.hasSuffix("Plain")} ?? source.lines.contains{$0.start>0}
        let lines=source.lines.map { row in
          func cue(_ part:File.Part)->Line.Word? {
            guard !part.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,
                  part.start>=0,part.dur>=0 else {return nil}
            return .init(time:part.start/1000,text:part.text,end:(part.start+part.dur)/1000)
          }
          let parts=(row.parts ?? []).compactMap(cue)
          let translations=(row.translations ?? []).filter{$0.count==2}
          let translation=(translations.first{$0[0]=="en"} ?? translations.first)?.last ?? ""
          return Line(time:row.start/1000,words:row.instrumental==true ? "":row.text,
                      translation:translation,syllables:parts,pronunciation:row.romanization ?? "",
                      language:source.language ?? "",finish:(row.start+row.dur)/1000,translations:Dictionary(translations.map{(LyricLanguage.normalize($0[0]),$0[1])},uniquingKeysWith:{a,_ in a}),romanCues:row.timed_roman?.compactMap(cue))
        }
        var s=LyricSheet(lines:timed ? lines:[],plain:timed ? "":lines.map(\.words).joined(separator:"\n"),
                         credit:credit+" · local ytm-rs")
        if !timed {s.plainRows=lines}
        if let credit=source.unison,credit.video_id==id {
          let base=URL(string:"https://unison.betterlyrics.org")!
          s.sourceURL=base.appending(path:"song").appending(component:id)
          if let pair=credit.submitter,pair.count==2 {
            s.author=String(pair[0].prefix(100))
            s.authorURL=base.appending(path:"curator").appending(component:pair[1])
          }
        }
        if let variant=LyricSource(rawValue:source.provider) {
          s.sourceVariant=variant.rawValue
          s.credit=variant.title+" · local ytm-rs"
        }
        if s.valid(for:song) && (order?.rank(s) ?? s.priority) > (order?.rank(best) ?? best.priority) {best=s}
      }
    }
    return best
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
    default: "local"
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
