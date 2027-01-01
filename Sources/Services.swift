import SwiftUI
import ImageIO

// URLSession on macOS uses system proxies, while command-line launches can
// supply an explicit HTTPS proxy through the environment.
enum MusicNetwork {
  static let proxy = ProcessInfo.processInfo.environment["HTTPS_PROXY"].flatMap(URL.init(string:))
  static let session = makeSession()
  // Give stream resolution and audio their own connections so large cover
  // grids cannot queue ahead of the bytes needed to start playback.
  static let playback = makeSession(audio:true)
  static let lyrics = makeSession()
  static let artwork = makeSession(thumbnails:true)
  private static func makeSession(audio:Bool=false,thumbnails:Bool=false) -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    if audio {
      config.timeoutIntervalForResource=16
      config.waitsForConnectivity=false
      config.networkServiceType = .responsiveAV
    } else {config.timeoutIntervalForResource=22}
    if thumbnails {config.urlCache=nil;config.httpMaximumConnectionsPerHost=4}
    if let proxy, proxy.scheme == "http", let host = proxy.host, let port = proxy.port {
      config.connectionProxyDictionary = ["HTTPSEnable":1,"HTTPSProxy":host,"HTTPSPort":port]
    }
    return URLSession(configuration:config)
  }
}

enum Kind: String, CaseIterable, Sendable {
  case song = "Songs", artist = "Artists", album = "Albums", playlist = "Playlists"
  var filter: String {
    switch self {
    case .song: "EgWKAQIIAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
    case .artist: "EgWKAQIgAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
    case .album: "EgWKAQIYAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"
    case .playlist: "EgeKAQQoADgBahIQAxAEEAkQDhAKEAUQERAQEBU%3D"
    }
  }
}

struct MusicCard: Identifiable, Sendable {
  let id: String
  let kind: Kind
  let title: String
  let subtitle: String
  let image: String?
  var track: LikedTrack?
  var credits = [MusicCard]()
  static func recording(_ t: LikedTrack) -> Self {
    .init(id:t.uri ?? t.id,kind:.song,title:t.song.title,subtitle:t.song.artist,image:t.image,track:t)
  }
  var album: Self? {
    guard let t = track, let key = t.albumID, !t.song.album.isEmpty else { return nil }
    return .init(id:key,kind:.album,title:t.song.album,subtitle:t.song.artist,image:t.image)
  }
}
extension Array where Element == MusicCard {
  func only(_ type:Kind) -> Self { filter { $0.kind == type } }
  var songs:[LikedTrack] { compactMap(\.track) }
  var unique:Self { var seen = Set<String>(); return filter { seen.insert($0.id).inserted } }
}

// Only parse playable rows and collection links in content shelves. In particular,
// menu entries and recommendation overlays must never become queue items.
enum MusicRows {
  typealias Obj = [String:Any]
  static func at(_ value:Any?, _ keys:String...) -> Any? {
    keys.reduce(value) { ($0 as? Obj)?[$1] }
  }
  static func runs(_ value:Any?) -> [Obj] { at(value,"runs") as? [Obj] ?? [] }
  static func label(_ value:Any?) -> String { runs(value).compactMap { $0["text"] as? String }.joined() }
  static func browse(_ value:Any?) -> String? { at(value,"navigationEndpoint","browseEndpoint","browseId") as? String }
  static func artwork(_ item:Obj) -> String? {
    let base = item["thumbnailRenderer"] ?? item["thumbnail"]
    let pictures = (at(base,"musicThumbnailRenderer","thumbnail","thumbnails") ?? at(base,"thumbnails")) as? [Obj]
    guard let raw = pictures?.last?["url"] as? String else { return nil }
    if raw.contains("googleusercontent.com"), let end = raw.lastIndex(of:"=") {
      return String(raw[..<end]) + "=w800-h800-l90-rj"
    }
    return raw
  }
  static func row(_ item:Obj, parent:MusicCard?) -> MusicCard? {
    let flex = (item["flexColumns"] as? [Obj] ?? []).compactMap { at($0,"musicResponsiveListItemFlexColumnRenderer","text") as? Obj }
    let fixed = (item["fixedColumns"] as? [Obj] ?? []).map { label(at($0,"musicResponsiveListItemFixedColumnRenderer","text")) }
    let titleField = flex.first ?? item["title"] as? Obj
    let title = label(titleField)
    guard !title.isEmpty else { return nil }
    let first = runs(titleField).first
    let details = Array(flex.dropFirst()) + [item["longBylineText"],item["subtitle"]].compactMap { $0 as? Obj }
    let fields = details.map(label)
    let links = details.flatMap { runs($0) }
    let image = artwork(item)
    if let id = browse(item) ?? browse(first) {
      let kind:Kind
      if id.hasPrefix("UC") { kind = .artist }
      else if id.hasPrefix("MPRE") { kind = .album }
      else if id.hasPrefix("VL") { kind = .playlist }
      else { return nil }
      return .init(id:id,kind:kind,title:title,subtitle:fields.first ?? "",image:image)
    }
    guard let video = (at(item,"playlistItemData","videoId") ?? item["videoId"] ?? at(first,"navigationEndpoint","watchEndpoint","videoId") ?? at(item,"navigationEndpoint","watchEndpoint","videoId")) as? String,
          video.wholeMatch(of:/[A-Za-z0-9_-]{11}/) != nil else { return nil }
    let albumLink = links.first { browse($0)?.hasPrefix("MPRE") == true }
    let artistLink = links.first { browse($0)?.hasPrefix("UC") == true }
    let album = parent?.kind == .album ? parent : nil
    let parts = (fields.first ?? "").components(separatedBy:" • ").filter { !["Song","Video",""].contains($0) }
    let artist = parts.first ?? artistLink?["text"] as? String ?? album?.subtitle ?? parent?.title ?? ""
    let name = album?.title ?? albumLink?["text"] as? String ?? ""
    let times = fixed + [label(item["lengthText"])] + parts
    let stamp = times.first { $0.wholeMatch(of:/\d{1,3}:\d\d(?::\d\d)?/) != nil } ?? ""
    let duration = stamp.split(separator:":").reduce(0.0) { $0*60 + (Double($1) ?? 0) }
    let info = SongInfo(title:title,artist:artist,album:name,duration:duration)
    let track = LikedTrack(song:info,source:"YouTube Music",uri:video,file:nil,image:image ?? album?.image,
      albumID:browse(albumLink) ?? album?.id,artistID:browse(artistLink) ?? album?.track?.artistID)
    var song = MusicCard.recording(track)
    song.credits = links.compactMap { link -> MusicCard? in
      guard let id = browse(link), id.hasPrefix("UC"), let name = link["text"] as? String, !name.isEmpty else { return nil }
      return MusicCard(id:id,kind:.artist,title:name,subtitle:"Artist",image:nil)
    }.unique
    if !song.credits.isEmpty {
      song.track?.artists = song.credits.map { .init(id:$0.id,name:$0.title) }
    }
    return song
  }

  static func shelves(_ root:Obj) -> [Obj] {
    let tabs = at(root,"contents","singleColumnBrowseResultsRenderer","tabs") as? [Obj]
    return at(tabs?.first,"tabRenderer","content","sectionListRenderer","contents") as? [Obj] ?? []
  }
  static func albumFeed(_ root:Obj) -> Feed? {
    for shelf in shelves(root) {
      let header = at(shelf,"musicCarouselShelfRenderer","header","musicCarouselShelfBasicHeaderRenderer") as? Obj
      // Albums and Singles can share the same browse ID but have different params.
      guard label(header?["title"]).lowercased() == "albums" else { continue }
      let link = at(runs(header?["title"]).first,"navigationEndpoint","browseEndpoint")
        ?? at(header,"moreContentButton","buttonRenderer","navigationEndpoint","browseEndpoint")
      guard let id = at(link,"browseId") as? String, !id.isEmpty else { continue }
      return .discography(id,at(link,"params") as? String)
    }
    return nil
  }
  static func gridPage(_ root:Obj) -> ([MusicCard],String?) {
    let grid = at(root,"continuationContents","gridContinuation") as? Obj
      ?? shelves(root).compactMap { $0["gridRenderer"] as? Obj }.first
    let next = (grid?["continuations"] as? [Obj])?.first
    let token = at(next,"nextContinuationData","continuation") as? String
    let rows = grid.map { parse(["contents":$0]) } ?? parse(root)
    return (rows.only(.album),token)
  }

  static func parse(_ root: Obj, parent: MusicCard? = nil, category: (String,String)->Void = { _,_ in }) -> [MusicCard] {
    var rows = [MusicCard]()
    var context = parent
    func visit(_ node:Any?) {
      if let array = node as? [Obj] { for part in array { visit(part) }; return }
      guard let dict = node as? Obj else { return }
      if let button = dict["musicNavigationButtonRenderer"] as? Obj,
         let endpoint = at(button,"clickCommand","browseEndpoint") as? Obj,
         endpoint["browseId"] as? String == "FEmusic_moods_and_genres_category",
         let params = endpoint["params"] as? String {
        category(label(button["buttonText"]),params)
        return
      }
      for key in ["musicResponsiveListItemRenderer","musicTwoRowItemRenderer","playlistPanelVideoRenderer"] {
        if let value = dict[key] as? Obj {
          if let row = row(value,parent:context) { rows.append(row) }
          return
        }
      }
      if let header = dict["musicResponsiveHeaderRenderer"] as? Obj, let p = parent, p.kind == .album {
        let name = label(header["straplineTextOne"])
        if !name.isEmpty { context = .init(id:p.id,kind:p.kind,title:p.title,subtitle:name,image:artwork(header) ?? p.image) }
      }
      if let tabs = dict["tabs"] as? [Obj] { visit(tabs.first); visit(dict["secondaryContents"]); return }
      if let primary = dict["primaryRenderer"] { visit(primary); return }
      if parent?.kind == .album || parent?.kind == .playlist {
        if dict["musicCarouselShelfRenderer"] != nil { return }
      }
      for key in ["contents","secondaryContents","items","content","tabbedRenderer","tabRenderer","tabbedSearchResultsRenderer","singleColumnBrowseResultsRenderer","twoColumnBrowseResultsRenderer","sectionListRenderer","musicShelfRenderer","musicPlaylistShelfRenderer","musicCarouselShelfRenderer","gridRenderer","singleColumnMusicWatchNextResultsRenderer","watchNextTabbedResultsRenderer","musicQueueRenderer","playlistPanelRenderer","playlistPanelVideoWrapperRenderer"] {
        if let child = dict[key] { visit(child) }
      }
    }
    visit(root["contents"])
    return rows.unique
  }
}

enum Feed: Hashable, Sendable {
  case discography(String,String?)
  case home, explore, category(String), chart(String), search(String,Kind), collection(String), radio(String)
}
actor MusicAPI {
  static let shared = MusicAPI()
  private var categories = [String:String]()
  func category(_ name:String) async throws -> [MusicCard] {
    if categories.isEmpty { _ = try await get(.explore) }
    let aliases = ["r&b":"r&b & soul","hip-hop":"hip-hop","electronic":"dance & electronic",
                   "indie":"indie & alternative","alternative":"indie & alternative"]
    let key = name.lowercased()
    guard let params = categories[aliases[key] ?? key] else { return [] }
    return try await get(.category(params))
  }
  private struct ResultPage:Sendable {
    let cards:[MusicCard]
    var albums:Feed?
  }
  private var cache = [Feed:(Date,ResultPage)]()
  func albums(for artistID:String) async throws -> [MusicCard] {
    guard let feed = cache[.collection(artistID)]?.1.albums else { return [] }
    return try await get(feed)
  }
  private struct Request {
    let token=UUID()
    let task:Task<ResultPage,Error>
    var readers=Set<UUID>()
  }
  private var pending = [Feed:Request]()
  private func release(_ feed:Feed,_ reader:UUID) {
    pending[feed]?.readers.remove(reader)
    if pending[feed]?.readers.isEmpty == true {pending.removeValue(forKey:feed)?.task.cancel()}
  }
  func get(_ feed:Feed, parent:MusicCard? = nil) async throws -> [MusicCard] {
    try Task.checkCancellation()
    if let (date,items) = cache[feed], Date().timeIntervalSince(date) < 600 { return items.cards }
    let reader=UUID()
    if pending[feed] == nil {
      pending[feed]=Request(task:Task {try await load(feed,parent:parent)})
    }
    pending[feed]?.readers.insert(reader)
    guard let flight=pending[feed] else {throw CancellationError()}
    defer {release(feed,reader)}
    let items=try await withTaskCancellationHandler {
      try await flight.task.value
    } onCancel: {Task {await self.release(feed,reader)}}
    try Task.checkCancellation()
    guard pending[feed]?.token == flight.token else {throw CancellationError()}
    if !items.cards.isEmpty {
      if cache.count >= 24, let oldest = cache.min(by:{ $0.value.0 < $1.value.0 })?.key { cache[oldest] = nil }
      cache[feed] = (Date(),items)
    }
    return items.cards
  }
  private func load(_ feed:Feed, parent:MusicCard?) async throws -> ResultPage {
    var method = "browse"
    var body: [String:Any] = [:]
    switch feed {
    case .home: body["browseId"] = "FEmusic_home"
    case .explore: body["browseId"] = "FEmusic_explore"
    case .category(let params): body = ["browseId":"FEmusic_moods_and_genres_category","params":params]
    case .chart(let region):
      body = ["browseId":"FEmusic_charts","params":"sgYPRkVtdXNpY19leHBsb3Jl","formData":["selectedValues":[region]]]
    case .discography(let id,let params):
      body["browseId"] = id
      body["params"] = params
    case .collection(let id): body["browseId"] = id
    case .radio(let id):
      method = "next"
      body = ["playlistId":"RDAMVM"+id,"params":"wAEB8gECeAE%3D","isAudioOnly":true,"enablePersistentPlaylistPanel":true,"tunerSettingValue":"AUTOMIX_SETTING_NORMAL"]
    case .search(let query,let type):
      method = "search"
      body = ["query":query,"params":type.filter]
    }
    let root = try await response(method,body)
    if case .discography = feed {
      var (cards,next) = MusicRows.gridPage(root)
      var seen = Set<String>()
      while let token = next, !token.isEmpty, seen.insert(token).inserted {
        try Task.checkCancellation()
        let page = try await response("browse",["continuation":token])
        let (more,following) = MusicRows.gridPage(page)
        guard !more.isEmpty else { break }
        cards += more
        next = following
      }
      guard !cards.isEmpty else { throw URLError(.cannotParseResponse) }
      return ResultPage(cards:cards.unique)
    }
    let rows = MusicRows.parse(root,parent:parent) { title,params in
      categories[title.lowercased()] = params
    }
    return ResultPage(cards:rows,albums:MusicRows.albumFeed(root))
  }
  private func response(_ method:String,_ fields:[String:Any]) async throws -> MusicRows.Obj {
    var body = fields
    body["context"] = ["client":["clientName":"WEB_REMIX","clientVersion":"1.20261210.01.00","hl":"en","gl":"MY"]]
    var request = URLRequest(url:URL(string:"https://music.youtube.com/youtubei/v1/\(method)?prettyPrint=false")!,timeoutInterval:15)
    request.httpMethod = "POST"
    request.setValue("application/json",forHTTPHeaderField:"Content-Type")
    request.httpBody = try JSONSerialization.data(withJSONObject:body)
    let (data,response) = try await MusicNetwork.session.data(for:request)
    guard (response as? HTTPURLResponse)?.statusCode == 200,
      let root = try JSONSerialization.jsonObject(with:data) as? MusicRows.Obj else { throw URLError(.badServerResponse) }
    if let token = MusicRows.at(root,"responseContext","visitorData") as? String {
      await MusicStreams.shared.remember(token)
    }
    return root
  }
}

struct DecodedArt:Sendable {
  let image:CGImage
  let accent:Int
  var secondary:Int? = nil
  static func decode(_ bytes:Data,limit:Int)->Self? {
    guard bytes.count < 24_000_000,let source=CGImageSourceCreateWithData(bytes as CFData,nil),
      let bitmap=CGImageSourceCreateThumbnailAtIndex(source,0,[
        kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:limit,
        kCGImageSourceShouldCacheImmediately:true,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary)
    else { return nil }
    var rgb=0xf07b70
    var secondary:Int?
    if limit >= 320, let context=CGContext(data:nil,width:16,height:16,bitsPerComponent:8,bytesPerRow:64,
        space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
       let data=context.data?.assumingMemoryBound(to:UInt8.self) {
      context.interpolationQuality = .medium
      context.draw(bitmap,in:CGRect(x:0,y:0,width:16,height:16))
      var bins=Array(repeating:(w:0,r:0,g:0,b:0),count:64)
      for i in stride(from:0,to:1024,by:4) {
        let r=Int(data[i]),g=Int(data[i+1]),b=Int(data[i+2])
        let hi=max(r,g,b), lo=min(r,g,b)
        guard data[i+3]>210,hi-lo>13,hi>36,lo<229 else {continue}
        let index=(r/64)*16+(g/64)*4+b/64
        let weight=min(120,hi-lo)
        let old=bins[index]
        bins[index]=(old.w+weight,old.r+r*weight,old.g+g*weight,old.b+b*weight)
      }
      if let bin=bins.max(by:{$0.w<$1.w}),bin.w>0 {
        func tint(_ v:(w:Int,r:Int,g:Int,b:Int))->Int {
          let lo=min(v.r,v.g,v.b),hi=max(v.r,v.g,v.b)
          let lift=v.g==lo ? 125:105
          func tone(_ x:Int)->Int {lift+(x-lo)*(231-lift)/max(1,hi-lo)}
          return tone(v.r)<<16 | tone(v.g)<<8 | tone(v.b)
        }
        rgb=tint(bin)
        // Skip neighbouring shades of the dominant hue.
        for candidate in bins.sorted(by:{$0.w>$1.w}) where candidate.w>bin.w/18 {
          let other=tint(candidate)
          let distance=[0,8,16].reduce(0){sum,shift in
            sum+abs(((rgb>>shift)&255)-((other>>shift)&255))
          }
          if distance>85 {secondary=other;break}
        }
      }
    }
    return .init(image:bitmap,accent:rgb,secondary:secondary)
  }
}
@MainActor final class CoverStore {
  static let shared = CoverStore()
  private final class Box:NSObject {
    let art:DecodedArt
    lazy var thumbnail = NSImage(cgImage:art.image,size:.zero)
    init(_ art:DecodedArt) { self.art=art }
  }
  private struct Flight {
    let task:Task<DecodedArt?,Never>
    var readers=Set<UUID>()
    let token=UUID()
  }
  private let images=NSCache<NSString,Box>()
  private var requests=[String:Flight]()
  private let pressure = DispatchSource.makeMemoryPressureSource(eventMask:[.warning,.critical],queue:.main)
  init() {
    images.totalCostLimit=8*1024*1024
    images.countLimit=96
    pressure.setEventHandler { [weak self] in
      Task { @MainActor in self?.images.removeAllObjects() }
    }
    pressure.resume()
  }
  private func release(_ key:String,_ id:UUID) {
    requests[key]?.readers.remove(id)
    if requests[key]?.readers.isEmpty == true { requests.removeValue(forKey:key)?.task.cancel() }
  }
  func fetch(_ input:String?,pixels:Int=768) async -> DecodedArt? {
    await box(input,pixels:pixels)?.art
  }
  private func box(_ input:String?,pixels:Int) async -> Box? {
    guard var path=input,!Task.isCancelled else { return nil }
    if pixels <= 320 { path=path.replacingOccurrences(of:"=w800-h800",with:"=w\(pixels)-h\(pixels)") }
    guard let url=URL(string:path),url.scheme=="https" else { return nil }
    let key=String(pixels)+path
    if let hit=images.object(forKey:key as NSString) { return hit }
    let id=UUID()
    if requests[key] == nil {
      let task=Task.detached(priority:.utility) { () -> DecodedArt? in
        guard let (data,response)=try? await MusicNetwork.artwork.data(from:url),
          (response as? HTTPURLResponse)?.statusCode == 200,!Task.isCancelled else { return nil }
        return DecodedArt.decode(data,limit:pixels)
      }
      requests[key]=Flight(task:task)
    }
    requests[key]?.readers.insert(id)
    guard let flight=requests[key] else { return nil }
    let art=await withTaskCancellationHandler {
      await flight.task.value
    } onCancel: { Task { @MainActor in self.release(key,id) } }
    if requests[key]?.token == flight.token {
      requests[key]=nil
      if let art {
        let cached = Box(art)
        images.setObject(cached,forKey:key as NSString,cost:art.image.bytesPerRow*art.image.height)
        return Task.isCancelled ? nil:cached
      }
    }
    guard !Task.isCancelled, let art else { return nil }
    return images.object(forKey:key as NSString) ?? Box(art)
  }
  func load(_ path:String?,pixels:Int=768) async -> NSImage? {
    await box(path,pixels:pixels)?.thumbnail
  }
}

struct VideoOption: Identifiable, Sendable {
  let id: String
  let title: String
  var offset = 0.0
  func link(at seconds: Double) -> URL? {
    guard id.wholeMatch(of:/[A-Za-z0-9_-]{11}/) != nil else { return nil }
    let time = seconds + offset
    let start = time.isFinite ? Int(min(86400,max(0,time))) : 0
    return URL(string:"https://www.youtube.com/watch?v=\(id)&t=\(start)s")
  }
}

extension MusicRows {
  static func pairedVideo(_ root: Obj, song: String) -> VideoOption? {
    let tabs = at(root,"contents","singleColumnMusicWatchNextResultsRenderer","tabbedRenderer",
                  "watchNextTabbedResultsRenderer","tabs") as? [Obj] ?? []
    for tab in tabs {
      let rows = at(tab,"tabRenderer","content","musicQueueRenderer","content",
                    "playlistPanelRenderer","contents") as? [Obj] ?? []
      for row in rows {
        guard let wrapper = row["playlistPanelVideoWrapperRenderer"] as? Obj,
              at(wrapper,"primaryRenderer","playlistPanelVideoRenderer","videoId") as? String == song,
              let alternatives = wrapper["counterpart"] as? [Obj] else { continue }
        for entry in alternatives {
          guard let video = at(entry,"counterpartRenderer","playlistPanelVideoRenderer") as? Obj,
                let id = video["videoId"] as? String, id != song,
                id.wholeMatch(of:/[A-Za-z0-9_-]{11}/) != nil,
                let type = at(video,"navigationEndpoint","watchEndpoint","watchEndpointMusicSupportedConfigs",
                              "watchEndpointMusicConfig","musicVideoType") as? String,
                ["MUSIC_VIDEO_TYPE_OMV","MUSIC_VIDEO_TYPE_OFFICIAL_SOURCE_MUSIC","MUSIC_VIDEO_TYPE_UGC"].contains(type)
          else { continue }
          let segment = (at(entry,"segmentMap","segment") as? [Obj])?.first
          func number(_ key: String) -> Double? {
            if let n = segment?[key] as? NSNumber { return n.doubleValue }
            return Double(segment?[key] as? String ?? "")
          }
          var offset = 0.0
          if let a = number("counterpartVideoStartTimeMilliseconds"),
             let b = number("primaryVideoStartTimeMilliseconds") { offset = (a-b)/1000 }
          return VideoOption(id:id,title:label(video["title"]),offset:offset)
        }
      }
    }
    return nil
  }
}

extension MusicAPI {
  func videos(for id:String, song:SongInfo) async throws -> (paired:VideoOption?, choices:[VideoOption]) {
    if let root = try? await response("next",["videoId":id,"isAudioOnly":true,"enablePersistentPlaylistPanel":true]),
       let hit = MusicRows.pairedVideo(root,song:id) { return (hit,[]) }
    try Task.checkCancellation()
    let root = try await response("search",["query":song.artist+" "+song.title,
      "params":"EgWKAQIQAWoQEAMQBBAJEAoQBRAREBAQFQ%3D%3D"])
    let hits = MusicRows.parse(root) { _,_ in }.filter { $0.kind == .song && $0.id != id }
    return (nil,hits.prefix(6).map { VideoOption(id:$0.id,title:$0.title+" · "+$0.subtitle) })
  }
}
