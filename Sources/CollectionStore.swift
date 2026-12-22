import Foundation
import SQLite3
import Observation

// Only these fields may enter a sync operation. Never send a local URL,
// artwork bytes, the playback request or a provider session to the database.
struct SavedRecording: Codable, Equatable, Sendable {
  var video:String
  var song:SongInfo
  var art:String?
  var album:String?
  var artist:String?
  init?(_ track:LikedTrack) {
    guard track.source=="YouTube Music", let id=track.uri,
          id.wholeMatch(of:/[a-zA-Z0-9_-]{11}/) != nil else {return nil}
    video=id; song=track.song; art=Self.cover(track.image);album=track.albumID;artist=track.artistID
  }
  static func cover(_ raw:String?)->String? {
    guard let raw, let url=URL(string:raw), url.scheme=="https",
      let host=url.host?.lowercased(), host.hasSuffix(".ytimg.com") || host.hasSuffix(".googleusercontent.com") || host.hasSuffix(".ggpht.com"),
      url.query==nil,url.user==nil,url.password==nil else{return nil}
    return raw
  }
  var track:LikedTrack {
    .init(song:song,source:"YouTube Music",uri:video,file:nil,image:Self.cover(art),albumID:album,artistID:artist)
  }
}
struct Pin:Codable,Equatable,Sendable,Identifiable {
  let id:String, type:String, title:String, subtitle:String
  let image:String?
  init(_ card:MusicCard) {
    id=card.id;type=card.kind.rawValue;title=card.title;subtitle=card.subtitle
    image=SavedRecording.cover(card.image)
  }
  var card:MusicCard {
    .init(id:id,kind:Kind(rawValue:type) ?? .album,title:title,subtitle:subtitle,image:SavedRecording.cover(image))
  }
}
struct Mix:Codable,Identifiable,Equatable,Sendable {
  var id=UUID()
  var name:String
  var cover:UUID?
  var created=Date()
}
struct MixEntry:Codable,Identifiable,Equatable,Sendable {
  var id=UUID()
  var mix:UUID
  var rank:Double
  var recording:SavedRecording
  var track:LikedTrack { var value=recording.track;value.occurrence=id;return value }
}
struct ResumePoint:Codable,Equatable,Sendable {
  var song:SavedRecording
  var seconds:Double
  var waiting:[SavedRecording]
}
enum LibraryValue: Codable,Equatable,Sendable {
  case reaction(SavedRecording,Int,Date)
  case mix(Mix)
  case entry(MixEntry)
  case pin(Pin)
  case styles(StyleBook.Collection)
  case offset(String,Double)
  case preference(String,String)
  case history([SavedRecording])
  case resume(ResumePoint)
  var key:String {
    switch self {
    case .reaction(let t,_,_):return "reaction."+t.video
    case .mix(let v):return "mix."+v.id.uuidString
    case .entry(let v):return "entry."+v.mix.uuidString+"."+v.id.uuidString
    case .pin(let v):return "pin."+v.id
    case .styles:return "styles"
    case .offset(let id,_):return "offset."+id
    case .preference(let id,_):return "pref."+id
    case .history:return "history"
    case .resume:return "resume"
    }
  }
  var valid:Bool {
    func safe(_ r:SavedRecording)->Bool { SavedRecording(r.track) != nil && r.song.duration >= 0 && r.song.duration<864000 && r.song.title.count<4096 }
    switch self {
    case .reaction(let r,let n,_):return safe(r) && (n == 1 || n == -1)
    case .mix(let m):return !m.name.isEmpty && m.name.count<=160
    case .entry(let e):return e.rank.isFinite && safe(e.recording)
    case .pin(let p):return !p.id.isEmpty && Kind(rawValue:p.type) != nil && p.title.count<4096
    case .styles(let s):return s.style.tones.count==5 && s.saved.values.allSatisfy{$0.tones.count==5}
    case .offset(let id,let n):return abs(n)<=15 && id.wholeMatch(of:/video\.[a-zA-Z0-9_-]{11}/) != nil
    case .preference(let name,let value):return ["look","lyricsVisible","smartPlay"].contains(name) && value.count < 80
    case .history(let a):return a.count<=100 && a.allSatisfy(safe)
    case .resume(let r):return safe(r.song) && r.waiting.allSatisfy(safe) && r.seconds>=0
    }
  }
}
struct Mutation:Codable,Sendable {
  var key:String;var base:Int64;var op:UUID;var value:LibraryValue?
}
struct CloudRow:Codable,Sendable {
  var key:String;var revision:Int64;var op:UUID;var value:LibraryValue?
}
struct SyncBatch:Codable,Sendable {
  var changes:[CloudRow];var conflicts:[CloudRow]
}
struct Cell:Codable,Sendable {
  var revision:Int64=0
  var pending:UUID?
  var value:LibraryValue?
  var conflict:CloudRow?
}
enum StoreFailure:Error { case damaged, write, invalid, offline, expired, noConfig }
private final class Journal {
  private var db:OpaquePointer?
  init(_ file:URL) throws {
    try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true,
                                            attributes:[.posixPermissions:0o700])
    guard sqlite3_open(file.path,&db)==SQLITE_OK else {throw StoreFailure.write}
    try run("CREATE TABLE IF NOT EXISTS library(k TEXT PRIMARY KEY,v BLOB NOT NULL)")
  }
  deinit {sqlite3_close(db)}
  private func run(_ sql:String)throws {
    guard sqlite3_exec(db,sql,nil,nil,nil)==SQLITE_OK else{throw StoreFailure.write}
  }
  func load()throws -> ([String:Cell],Int64) {
    var s:OpaquePointer?
    guard sqlite3_prepare_v2(db,"SELECT k,v FROM library",-1,&s,nil)==SQLITE_OK else{throw StoreFailure.damaged}
    defer { sqlite3_finalize(s) }
    var rows=[String:Cell](),cursor:Int64=0
    let decoder=JSONDecoder()
    while true {
      let status=sqlite3_step(s)
      if status==SQLITE_DONE {break}
      guard status==SQLITE_ROW,let bytes=sqlite3_column_blob(s,1) else{throw StoreFailure.damaged}
      let key=String(cString:sqlite3_column_text(s,0)),data=Data(bytes:bytes,count:Int(sqlite3_column_bytes(s,1)))
      if key=="$cursor" {cursor=try decoder.decode(Int64.self,from:data)}
      else { rows[key]=try decoder.decode(Cell.self,from:data) }
    }
    return (rows,cursor)
  }
  func save(_ changes:[String:Cell],cursor:Int64) throws {
    try run("BEGIN IMMEDIATE")
    do {
      var s:OpaquePointer?
      guard sqlite3_prepare_v2(db,"INSERT OR REPLACE INTO library VALUES(?,?)",-1,&s,nil)==SQLITE_OK else{throw StoreFailure.write}
      defer {sqlite3_finalize(s)}
      let transient=unsafeBitCast(-1,to:sqlite3_destructor_type.self)
      func write(_ key:String,_ data:Data)throws {
        sqlite3_reset(s)
        guard sqlite3_bind_text(s,1,key,-1,transient)==SQLITE_OK,
              data.withUnsafeBytes({sqlite3_bind_blob(s,2,$0.baseAddress,Int32(data.count),transient)})==SQLITE_OK,
              sqlite3_step(s)==SQLITE_DONE else{throw StoreFailure.write}
      }
      let encoder=JSONEncoder()
      for (k,v) in changes {try write(k,encoder.encode(v))}
      try write("$cursor",encoder.encode(cursor))
      try run("COMMIT")
    } catch {try? run("ROLLBACK");throw error}
  }
}

@MainActor @Observable final class CollectionStore {
  let owner:UUID?
  let directory:URL
  let defaults:UserDefaults
  @ObservationIgnored private var journal:Journal?
  @ObservationIgnored var changed:(()->Void)?
  private(set) var rows=[String:Cell]()
  private(set) var cursor:Int64=0
  var issue=""
  var available:Bool {journal != nil}
  var pending:[Mutation] {
    rows.compactMap { key,row in
      guard let op=row.pending,row.conflict==nil else{return nil}
      return Mutation(key:key,base:row.revision,op:op,value:row.value)
    }.sorted {$0.key<$1.key}
  }
  var conflicts:[String] {rows.compactMap{$1.conflict == nil ? nil:$0}.sorted()}
  init(directory:URL,defaults:UserDefaults,owner:UUID?=nil) {
    self.owner=owner;self.directory=directory;self.defaults=defaults
    do {
      let db=try Journal(directory.appendingPathComponent("Library.sqlite"))
      (rows,cursor)=try db.load();journal=db
    } catch {issue="Couldn’t open your library. Your existing files have been kept."}
  }
  private func persist(_ diff:[String:Cell],_ next:Int64)->Bool {
    do {
      guard let journal else{throw StoreFailure.damaged}
      try journal.save(diff,cursor:next)
      for (k,v) in diff {rows[k]=v}
      cursor=next;issue=""
      return true
    } catch {issue="Couldn’t save changes. Check available disk space and try again.";return false}
  }
  @discardableResult func edit(_ values:[LibraryValue],remove:[String]=[])->Bool {
    var diff=[String:Cell]()
    for key in remove {diff[key]=Cell(revision:rows[key]?.revision ?? 0,pending:owner==nil ? nil:UUID(),conflict:rows[key]?.conflict)}
    for v in values {
      guard v.valid else {issue="This item could not be saved.";return false}
      let old=rows[v.key]
      if old?.value==v && old?.conflict==nil {continue}
      diff[v.key]=Cell(revision:old?.revision ?? 0,pending:owner==nil ? nil:UUID(),value:v,conflict:old?.conflict)
    }
    if diff.isEmpty{return true}
    guard persist(diff,cursor) else{return false}
    changed?()
    return true
  }
  // Apply rows and cursor together. A response cannot acknowledge an edit
  // made after its request or silently discard a conflicting local edit.
  func receive(_ page:SyncBatch,sent:[Mutation])throws {
    let origin=Dictionary(uniqueKeysWithValues:sent.map{($0.key,$0.op)})
    var diff=[String:Cell](),next=cursor
    for r in page.changes+page.conflicts {
      guard r.revision>0,r.value.map({$0.key==r.key && $0.valid}) ?? true else{throw StoreFailure.invalid}
      var local=diff[r.key] ?? rows[r.key] ?? Cell()
      guard r.revision>local.revision else{continue}
      if let pending=local.pending,pending != r.op && local.value != r.value {
        if origin[r.key]==r.op {local.revision=r.revision}
        else {local.conflict=r}
      } else {local=Cell(revision:r.revision,value:r.value)}
      diff[r.key]=local
    }
    for row in page.changes {next=max(next,row.revision)}
    if !diff.isEmpty || next != cursor {guard persist(diff,next) else{throw StoreFailure.write}}
  }
  func resolve(_ key:String,keepMine:Bool) {
    guard let row=rows[key],let server=row.conflict else{return}
    let v=Cell(revision:server.revision,pending:keepMine ? UUID():nil,value:keepMine ? row.value:server.value)
    if persist([key:v],cursor) {changed?()}
  }
  var values:[LibraryValue] { rows.values.compactMap(\.value) }
  var mixes:[Mix] {values.compactMap {if case .mix(let m)=$0{return m};return nil}.sorted{$0.created>$1.created}}
  var pins:[Pin] {values.compactMap {if case .pin(let p)=$0{return p};return nil}.sorted{$0.title.localizedStandardCompare($1.title) == .orderedAscending}}
  func entries(_ id:UUID)->[MixEntry] {
    values.compactMap {if case .entry(let e)=$0,e.mix==id{return e};return nil}
      .sorted{$0.rank == $1.rank ? $0.id.uuidString<$1.id.uuidString : $0.rank<$1.rank}
  }
  func toggle(_ card:MusicCard) {
    let v=LibraryValue.pin(Pin(card))
    if rows[v.key]?.value != nil {edit([],remove:[v.key])} else {edit([v])}
  }
  func append(_ list:[SavedRecording],to mix:Mix,new:Bool=false)->Bool {
    let start=entries(mix.id).last?.rank ?? 0
    let additions=list.enumerated().map {LibraryValue.entry(MixEntry(mix:mix.id,rank:start+Double($0.offset+1)*1024,recording:$0.element))}
    return edit((new ? [.mix(mix)]:[])+additions)
  }
  func move(_ entry:MixEntry,to target:UUID) {
    var all=entries(entry.mix)
    guard let i=all.firstIndex(where:{$0.id==entry.id}),let j=all.firstIndex(where:{$0.id==target}),i != j else{return}
    all.remove(at:i);all.insert(entry,at:j)
    let lo=j>0 ? all[j-1].rank:all[1].rank-2048
    let hi=j+1<all.count ? all[j+1].rank:lo+2048
    if hi-lo>0.00001 {all[j].rank=(lo+hi)/2;edit([.entry(all[j])])}
    else {for k in all.indices {all[k].rank=Double(k+1)*1024};edit(all.map(LibraryValue.entry))}
  }
  var transferable:[LibraryValue] {
    values.filter {switch $0 {case .history,.resume:return false;default:return true}}
  }
  func merge(_ source:[LibraryValue])->Bool {
    // An existing explicit removal wins over the imported item.
    let missing=source.filter {value in
      if case .entry(let entry)=value,let parent=rows["mix."+entry.mix.uuidString],parent.value==nil {return false}
      return rows[value.key]==nil
    }
    return edit(missing)
  }
  func migrate(_ likes:[LikedTrack]) {
    guard owner==nil,!defaults.bool(forKey:"collection.imported.120"),available else{return}
    var values=[LibraryValue]()
    for (i,track) in likes.enumerated() {
      if let item=SavedRecording(track){values.append(.reaction(item,1,Date().addingTimeInterval(-Double(i))))}
    }
    if defaults.data(forKey:"lyrics.styles.v1") != nil {values.append(.styles(StyleBook(defaults).value))}
    for (key,v) in defaults.dictionaryRepresentation() where key.hasPrefix("timing.video.") {
      let value=LibraryValue.offset(String(key.dropFirst(7)),v as? Double ?? 0)
      if value.valid {values.append(value)}
    }
    if merge(values){defaults.set(true,forKey:"collection.imported.120")}
  }
}
