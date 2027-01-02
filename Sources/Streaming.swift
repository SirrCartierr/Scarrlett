@preconcurrency import AVFoundation
import Foundation
import Network
import AppKit

enum StreamIssue: LocalizedError {
  case unavailable(String)
  case missingAudio
  case media(Int)
  case invalidBlock
  case stalled
  case decoder

  var errorDescription: String? {
    switch self {
    case .unavailable(let reason): "YouTube Music declined playback. " + reason
    case .missingAudio: "No compatible audio was available for this recording."
    case .media(let code): "The audio server returned HTTP \(code)."
    case .invalidBlock: "The audio server returned an incomplete block."
    case .stalled: "Audio stopped loading. Press Play to retry."
    case .decoder: "The Mac couldn’t decode this stream. Try another recording."
    }
  }
}

extension URL {
  // Signed media links use either a query field or an HLS path component.
  var mediaExpiry:Date? {
    let q=URLComponents(url:self,resolvingAgainstBaseURL:false)?.queryItems
    var token=q?.first{$0.name=="expire" || $0.name=="expires"}?.value
    let path=pathComponents
    if token==nil,let i=path.firstIndex(of:"expire"),i+1<path.count {token=path[i+1]}
    guard let token,let secs=Double(token),secs.isFinite else {return nil}
    return Date(timeIntervalSince1970:secs)
  }
  func usable(at date:Date,margin:Double=45)->Bool {
    mediaExpiry.map{$0.timeIntervalSince(date)>margin} ?? true
  }
}

@MainActor final class PlaybackEvents {
  private let path=NWPathMonitor()
  private var observations=[NSObjectProtocol]()
  private var previous:NWPath?
  private weak var player:Player?
  init(_ player:Player) {
    self.player=player
    let nc=NSWorkspace.shared.notificationCenter
    for name in [NSWorkspace.willSleepNotification,NSWorkspace.didWakeNotification] {
      let waking=name==NSWorkspace.didWakeNotification
      observations.append(nc.addObserver(forName:name,object:nil,queue:.main){ [weak player] _ in
        Task { @MainActor in player?.powerChanged(waking:waking) }
      })
    }
    path.pathUpdateHandler={ [weak self] value in
      Task { @MainActor in self?.changed(value) }
    }
    path.start(queue:DispatchQueue(label:"Scarrlett.network"))
  }
  private func changed(_ path:NWPath) {
    defer {previous=path}
    guard let old=previous else {return}
    let changed=[NWInterface.InterfaceType.wifi,.wiredEthernet,.cellular,.other].contains {
      old.usesInterfaceType($0) != path.usesInterfaceType($0)
    }
    guard path.status != old.status || changed else {return}
    player?.networkChanged(available:path.status == .satisfied)
  }
  isolated deinit {
    path.cancel()
    for token in observations {NSWorkspace.shared.notificationCenter.removeObserver(token)}
  }
}

struct AudioSource: Sendable {
  let url: URL
  let length: Int
  let duration: Double
  var averageKbps:Int? {
    guard duration.isFinite,duration>0 else{return nil}
    let rate=Double(length)*0.008/duration
    return (1...5000).contains(rate) ? Int(rate.rounded()):nil
  }
  // Inject the exact same range protocol for deterministic, offline tests.
  var readRange: (@Sendable (Range<Int>) async throws -> Data)? = nil
}

struct TrackStreams: Sendable {
  let files: [AudioSource]
  let playlist: URL?
}

// Unofficial public YouTube Music playback. Follow the signed-out flow used
// by ytm-rs 0.4.2, using the AAC formats that AVFoundation can decode.
actor MusicStreams {
  static let shared = MusicStreams()
  static let agent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
  private var opening:Task<String,Error>?
  private struct Lookup { let generation:UUID;let started:Date;let task:Task<TrackStreams,Error> }
  private var lookups=[String:Lookup]()
  private var epoch=UUID()
  func invalidate() {
    epoch=UUID()
    refreshed = .distantPast
    visitor=""
    opening?.cancel();opening=nil
    for work in lookups.values {work.task.cancel()}
    lookups.removeAll()
  }
  private var visitor = ""
  private var refreshed = Date.distantPast

  func remember(_ value: String) {
    guard !value.isEmpty else { return }
    visitor = value
    refreshed = Date()
  }

  // Likes can be opened before the first search of a session.
  private func sessionID() async throws -> String {
    if !visitor.isEmpty && Date().timeIntervalSince(refreshed) < 1800 { return visitor }
    if let opening { return try await opening.value }
    let version=epoch
    let task=Task { try await openSession() }
    opening=task
    defer { if epoch==version {opening=nil} }
    return try await task.value
  }
  private func openSession() async throws ->String {
    var request = URLRequest(url: URL(string:"https://music.youtube.com/")!, cachePolicy:.reloadIgnoringLocalCacheData, timeoutInterval:10)
    request.setValue(Self.agent, forHTTPHeaderField:"User-Agent")
    let (data, _) = try await MusicNetwork.playback.data(for: request)
    try Task.checkCancellation()
    let page = String(decoding:data,as:UTF8.self)
    if let start = page.range(of: "\"VISITOR_DATA\":\"")?.upperBound,
       let end = page[start...].firstIndex(of:"\"") {
      remember(String(page[start..<end]))
    }
    return visitor
  }

  private static func mediaURL(_ value: Any?) -> URL? {
    guard let string = value as? String, let url = URL(string:string),
          url.scheme == "https", url.host?.hasSuffix(".googlevideo.com") == true else { return nil }
    return url
  }

  func resolve(_ id: String) async throws -> TrackStreams {
    try Task.checkCancellation()
    if let lookup=lookups[id] {
      if Date().timeIntervalSince(lookup.started)<8 {return try await lookup.task.value}
      lookup.task.cancel()
    }
    let generation=UUID()
    let work=Task { try await requestStreams(id) }
    lookups[id]=Lookup(generation:generation,started:Date(),task:work)
    defer {if lookups[id]?.generation==generation {lookups[id]=nil}}
    return try await work.value
  }
  private func requestStreams(_ id:String) async throws ->TrackStreams {
    let session = try await sessionID()
    let version = "1.02"
    let client = ["clientName":"VISIONOS", "clientVersion":version, "userAgent":Self.agent,
                  "deviceMake":"Apple", "deviceModel":"RealityDevice17,1", "osName":"visionOS",
                  "osVersion":"26.5.23O471", "hl":"en", "visitorData":session]
    let endpoint = URL(string:"https://www.youtube.com/youtubei/v1/player?prettyPrint=false")!
    var request = URLRequest(url:endpoint, timeoutInterval:12)
    request.httpMethod = "POST"
    request.allHTTPHeaderFields = ["Content-Type":"application/json", "Origin":"https://www.youtube.com",
                                    "User-Agent":Self.agent, "X-YouTube-Client-Name":"101",
                                    "X-YouTube-Client-Version":version, "X-Goog-Visitor-Id":session]
    request.httpBody = try JSONSerialization.data(withJSONObject:["context":["client":client],"videoId":id])
    let (data,response) = try await MusicNetwork.playback.data(for:request)
    try Task.checkCancellation()
    if let http = response as? HTTPURLResponse, http.statusCode != 200 {
      throw StreamIssue.media(http.statusCode)
    }
    typealias Object = [String:Any]
    guard let root = try JSONSerialization.jsonObject(with:data) as? Object,
          let status = root["playabilityStatus"] as? Object else { throw StreamIssue.missingAudio }
    if status["status"] as? String != "OK" {
      throw StreamIssue.unavailable(status["reason"] as? String ?? "Try another recording.")
    }
    guard let streams = root["streamingData"] as? Object else { throw StreamIssue.missingAudio }
    let formats = streams["adaptiveFormats"] as? [Object] ?? []
    var sources = [AudioSource]()
    for tag in [141,140,139] {
      let matches = formats.filter { $0["itag"] as? Int == tag && $0["drmFamilies"] == nil }
      let main = matches.first { ($0["audioTrack"] as? Object)?["audioIsDefault"] as? Bool == true }
      guard let format = main ?? matches.first, let url = Self.mediaURL(format["url"]), url.usable(at:Date()),
            let size = Int(format["contentLength"] as? String ?? ""), size > 0, size < Int.max/2 else { continue }
      let milliseconds = Double(format["approxDurationMs"] as? String ?? "") ?? 0
      sources.append(.init(url:url, length:size, duration:milliseconds/1000))
    }
    let playlist = Self.mediaURL(streams["hlsManifestUrl"]).flatMap{$0.usable(at:Date()) ? $0:nil}
    guard !sources.isEmpty || playlist != nil else { throw StreamIssue.missingAudio }
    return TrackStreams(files:sources,playlist:playlist)
  }

  func audioPlaylist(_ master: URL,saver:Bool=false) async throws -> URL {
    var request = URLRequest(url:master, timeoutInterval:12)
    request.setValue(Self.agent,forHTTPHeaderField:"User-Agent")
    let (data,_) = try await MusicNetwork.playback.data(for:request)
    let renditions = String(decoding:data,as:UTF8.self).split(whereSeparator:\.isNewline)
      .filter { $0.hasPrefix("#EXT-X-MEDIA:") && $0.contains("TYPE=AUDIO") }
    for tag in (saver ? ["233","234"]:["234","233"]) {
      for row in renditions where row.contains("GROUP-ID=\"\(tag)\"") {
        if let start = row.range(of:"URI=\"")?.upperBound, let end = row[start...].firstIndex(of:"\""),
           let url = Self.mediaURL(String(row[start..<end])) { return url }
      }
    }
    throw StreamIssue.missingAudio
  }
}

// AVFoundation can request the header, the tail and the same bytes again
// while opening an M4A. Each block is shared between requests and seeks.
@MainActor final class AudioRanges: NSObject, @preconcurrency AVAssetResourceLoaderDelegate {
  private let source: AudioSource
  var averageKbps:Int? {source.averageKbps}
  private let first = 128 * 1024
  private let block = 256 * 1024
  private var pending = [ObjectIdentifier:Task<Void,Never>]()
  private var blocks = [Int:Task<Data,Error>]()
  private var recent = [Int]()
  private var stopped = false
  private var received=Set<Int>()
  private var ids=[Int:UUID]()
  var onFirstBytes:(()->Void)?
  var onRetry:(()->Void)?
  private(set) var throughput=0.0
  var openingReady:Bool { received.contains(0) && (source.length <= first || received.contains(first)) }
  var metadataReady:Bool { source.length<=first+block || received.contains(first+((source.length-first-1)/block)*block) }
  var sufficientRate:Bool { throughput > Double(source.length)/max(1,source.duration)*1.4 }
  private var speculative:Bool
  private var paused=false
  private var gate=[UUID:CheckedContinuation<Void,Never>]()
  func promote() {speculative=false;unlock();warm()}
  func setPaused(_ value:Bool) {paused=value;if !value {unlock()}}
  private func unlock() {
    let pending=gate.values
    gate.removeAll()
    for ticket in pending {ticket.resume()}
  }
  private func waitForPlayback() async {
    let token=UUID()
    await withTaskCancellationHandler {
      await withCheckedContinuation { ticket in
        if Task.isCancelled || stopped || (!speculative && !paused) {ticket.resume()}
        else {gate[token]=ticket}
      }
    } onCancel: {
      Task { @MainActor [weak self] in self?.gate.removeValue(forKey:token)?.resume() }
    }
  }
  var url:URL {source.url}

  private(set) var failure: Error?

  init(_ source:AudioSource,speculative:Bool=false) { self.source=source;self.speculative=speculative }

  func item() -> AVPlayerItem {
    let asset = AVURLAsset(url:URL(string:"scarrlett://audio/\(UUID().uuidString).m4a")!)
    asset.resourceLoader.setDelegate(self,queue:.main)
    return AVPlayerItem(asset:asset)
  }

  func cancel() {
    stopped = true
    unlock()
    for task in pending.values { task.cancel() }
    for task in blocks.values { task.cancel() }
    blocks.removeAll();received.removeAll();ids.removeAll()
  }

  private nonisolated static func read(_ source:AudioSource, from start:Int,to end:Int,background:Bool) async throws ->Data {
    if let read=source.readRange {
      let data=try await read(start..<end)
      guard data.count == end-start else { throw StreamIssue.invalidBlock }
      return data
    }
    let url=source.url
    guard url.usable(at:Date(),margin:3) else {throw StreamIssue.media(410)}
    guard let address = URL(string:url.absoluteString + "&range=\(start)-\(end-1)") else {
      throw StreamIssue.invalidBlock
    }
    var request = URLRequest(url:address, cachePolicy:.reloadIgnoringLocalCacheData, timeoutInterval:5)
    request.setValue(MusicStreams.agent,forHTTPHeaderField:"User-Agent")
    request.networkServiceType=background ? .background:.responsiveAV
    let (data,response) = try await MusicNetwork.playback.data(for:request)
    guard let http = response as? HTTPURLResponse else { throw StreamIssue.invalidBlock }
    guard http.statusCode == 200 || http.statusCode == 206 else { throw StreamIssue.media(http.statusCode) }
    guard data.count == end-start, http.mimeType?.hasPrefix("text/") != true else {
      throw StreamIssue.invalidBlock
    }
    return data
  }

  func warm() {
    guard !stopped else { return }
    _=fetch(0)
    if source.length>first { _=fetch(first) }
    if source.length>first+block {
      _=fetch(first+((source.length-first-1)/block)*block)
      // Prepare the first block beyond the opening window before playback
      // consumes it. Queued tracks stay bounded until promoted.
      if !speculative && !paused { _=fetch(first+block) }
    }
  }
  // A queued item is eligible for immediate playback only after these
  // requests actually complete. The task itself isn't buffer evidence.
  func confirmOpening() async throws {
    warm()
    _=try await fetch(0).value
    if source.length>first { _=try await fetch(first).value }
    if source.length>first+block { _=try await fetch(first+((source.length-first-1)/block)*block).value }
    try Task.checkCancellation()
    if stopped || !openingReady || !metadataReady { throw CancellationError() }
  }
  private func fetch(_ start:Int) -> Task<Data,Error> {
    recent.removeAll { $0 == start }; recent.append(start)
    if let existing=blocks[start] { return existing }
    let end=min(source.length,start+(start==0 ? first:block))
    let id=UUID()
    ids[start]=id
    let task=Task(priority:speculative ? .utility:.userInitiated) { [weak self,source] () throws ->Data in
      let clock=ProcessInfo.processInfo.systemUptime
      do {
        try Task.checkCancellation()
        let data:Data
        do { data=try await Self.read(source,from:start,to:end,background:self?.speculative == true) }
        catch {
          try Task.checkCancellation()
          if case let StreamIssue.media(code)=error,[401,403,404,410,416,429].contains(code) {throw error}
          self?.onRetry?()
          try await Task.sleep(for:.milliseconds(180))
          data=try await Self.read(source,from:start,to:end,background:self?.speculative == true)
        }
        try Task.checkCancellation()
        if let self,self.ids[start]==id {
          self.received.insert(start)
          if start==0 {
            self.throughput=Double(data.count)/max(0.001,ProcessInfo.processInfo.systemUptime-clock)
            self.onFirstBytes?()
          }
        }
        return data
      } catch {
        if let self,self.ids[start]==id {
          self.ids[start]=nil; self.blocks[start]=nil;self.received.remove(start)
        }
        throw error
      }
    }
    blocks[start]=task
    if recent.count>32 {
      let evicted=recent.removeFirst()
      blocks[evicted]=nil;ids[evicted]=nil;received.remove(evicted)
    }
    return task
  }

  func resourceLoader(_ loader: AVAssetResourceLoader, didCancel request: AVAssetResourceLoadingRequest) {
    pending.removeValue(forKey:ObjectIdentifier(request))?.cancel()
  }

  func resourceLoader(_ loader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest) -> Bool {
    guard !stopped else { return false }
    if let info = request.contentInformationRequest {
      info.contentType = "public.mpeg-4-audio"
      info.contentLength = Int64(source.length)
      info.isByteRangeAccessSupported = true
    }
    guard let data = request.dataRequest else { request.finishLoading(); return true }
    let key = ObjectIdentifier(request)
    pending[key] = Task {
      defer { pending[key] = nil }
      var position = Int(data.currentOffset)
      let end = data.requestsAllDataToEndOfResource ? source.length :
        min(source.length,Int(data.requestedOffset) + data.requestedLength)
      do {
        while position < end {
          try Task.checkCancellation()
          let start = position < first ? 0 : first + ((position-first)/block)*block
          // Never allow an idle queue item to drain the full track.
          if (speculative || paused) && blocks[start]==nil {
            await waitForPlayback()
            try Task.checkCancellation()
            if stopped {throw CancellationError()}
          }
          let needed = fetch(start)
          let next = start == 0 ? first : start + block
          // Short AVFoundation reads can end exactly at a block boundary.
          // Prime a bounded runway independently of that request's end.
          if !speculative && !paused && next < source.length {
            let rate=Double(source.length)/max(1,source.duration)
            let depth=Int(min(5,max(2,ceil(rate*45/Double(block)))))
            for i in 0..<depth where next+i*block < source.length {
              _ = fetch(next+i*block)
            }
          }
          let bytes = try await needed.value
          try Task.checkCancellation()
          let limit = min(start + bytes.count,end)
          data.respond(with:bytes.subdata(in:(position-start)..<(limit-start)))
          position = limit
        }
        if !Task.isCancelled { request.finishLoading() }
      } catch {
        if !Task.isCancelled {
          failure = error
          request.finishLoading(with:error)
        }
      }
    }
    return true
  }
}

// Exactly one candidate may be attached to the active playback queue.
// Transfer ownership before mutating the logical queue at a handoff.
@MainActor final class PreparedTrack {
  let id:String
  let request:UUID
  let created:Date
  func usable(at date:Date)->Bool {
    let age=date.timeIntervalSince(created)
    guard age>=0,age<600,item?.status != .failed,loader?.failure==nil else {return false}
    guard let streams else {return age<8}
    guard !streams.files.isEmpty || streams.playlist != nil else {return false}
    return expiry.map{$0.timeIntervalSince(date)>45} ?? true
  }
  let lookup:Task<TrackStreams,Error>
  // The playback clock calls usable repeatedly. Parse each signed URL once.
  private var expiry:Date?
  var streams:TrackStreams? {
    didSet {expiry=(streams?.files.first?.url ?? streams?.playlist)?.mediaExpiry}
  }
  var rendition:URL?
  var loader:AudioRanges?
  var processor:StreamProcessor?
  var item:AVPlayerItem?
  var photo:DecodedArt?
  var photoTask:Task<Void,Never>?
  var worker:Task<Void,Never>?
  init(_ id:String,request:UUID,created:Date=Date(),resolve:@escaping @Sendable (String) async throws ->TrackStreams) {
    self.id=id;self.request=request;self.created=created
    lookup=Task(priority:.utility) { try await resolve(id) }
  }
  func cancel() {
    lookup.cancel();worker?.cancel();photoTask?.cancel();loader?.cancel()
  }
}
