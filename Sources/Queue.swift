import Foundation

extension LikedTrack {
  var queueID: String { occurrence?.uuidString ?? uri ?? file?.absoluteString ?? id }
  var matchKey: String { SongInfo.normalized(song.bareTitle) + "|" + SongInfo.normalized(song.lead) }
}

// Keep insertion order separately from the order visible in the drawer.
struct TrackQueue {
  private(set) var original = [LikedTrack]()
  private(set) var items = [LikedTrack]()
  // Explicit requests form a stable prefix until the listener drags a row.
  private var requests = Set<String>()
  var balanced=false
  var explicit:[LikedTrack] { items.filter{requests.contains($0.queueID)} }
  var shuffled = false {
    didSet {
      guard oldValue != shuffled else { return }
      items = original
      if shuffled { randomize() }
    }
  }
  private mutating func randomize() {
    let start = items.prefix { requests.contains($0.queueID) }.count
    guard items.count - start > 1 else { return }
    items[start...].shuffle()
    if balanced {
      for i in (start+1)..<items.count {
        let last=items[i-1].song
        let end=min(items.count,i+32)
        if let j=(i..<end).first(where:{items[$0].song.lead != last.lead && (last.album.isEmpty || items[$0].song.album != last.album)}) {
          items.swapAt(i,j)
        }
      }
      return
    }
    if items.map(\.queueID) == original.map(\.queueID) { items.swapAt(start,start+1) }
  }
  mutating func weave(_ pool:[LikedTrack],existing:inout Set<String>,interval:Int=3) {
    existing.formIntersection(items.map(\.queueID))
    guard existing.isEmpty else {return}
    var seen=Set(items.map(\.matchKey))
    var pending=pool.filter {seen.insert($0.matchKey).inserted}[...]
    var count=0
    var result=[LikedTrack]()
    for item in items {
      result.append(item); count+=1
      if count>=interval,let song=pending.popFirst() {
        result.append(song);existing.insert(song.queueID);count=0
      }
    }
    items=result
    if !shuffled {original=result}
    else {original.append(contentsOf:result.filter{existing.contains($0.queueID)})}
  }
  mutating func replace(_ list:[LikedTrack]) {
    requests.removeAll()
    var ids = Set<String>()
    original = list.filter { ids.insert($0.queueID).inserted }
    items = original
    if shuffled { randomize() }
  }
  mutating func request(_ track: LikedTrack, first: Bool,append:Bool=false) {
    if !first && requests.contains(track.queueID) { return }
    remove(track)
    func position(_ list:[LikedTrack])->Int {
      if first {return 0}
      if append {return list.count}
      return (list.lastIndex{requests.contains($0.queueID)} ?? -1)+1
    }
    let saved=position(original), visible=position(items)
    original.insert(track, at:saved)
    items.insert(track, at:visible)
    requests.insert(track.queueID)
  }
  mutating func insert(_ track:LikedTrack, first:Bool) {
    if first {
      remove(track)
      original.insert(track,at:0)
      items.insert(track,at:0)
    } else if !original.contains(where: { $0.queueID == track.queueID }) {
      original.append(track)
      items.append(track)
    }
  }
  mutating func remove(_ item:LikedTrack) {
    requests.remove(item.queueID)
    original.removeAll { $0.queueID == item.queueID }
    items.removeAll { $0.queueID == item.queueID }
  }
  mutating func move(_ id:String, to target:String) {
    guard let i = items.firstIndex(where: { $0.queueID == id }),
      let j = items.firstIndex(where: { $0.queueID == target }), i != j else { return }
    requests.removeAll()
    items.insert(items.remove(at:i),at:j)
    if !shuffled { original = items }
    else if let from=original.firstIndex(where:{$0.queueID == id}) {
      let moved=original.remove(at:from)
      let anchor=original.firstIndex(where:{$0.queueID == target})!
      original.insert(moved,at:anchor + (i < j ? 1:0))
    }
  }
}

extension Player {
  func hideDiscovery(_ key:String) {
    browser.hidden.insert(key)
    for item in radio.items where !browser.allows(item) {radio.remove(item)}
    for item in upcoming where smartIDs.contains(item.queueID) && !browser.allows(item) {
      smartIDs.remove(item.queueID)
      manual.remove(item)
    }
    prepareNext()
  }
  var upcoming:[LikedTrack] { manual.items }
  var suggested:[LikedTrack] { radio.items }
  var nextTrack:LikedTrack? { upcoming.first ?? (autoplay && !loop ? suggested.first : nil) }
  func enqueue(_ item:LikedTrack, first:Bool = false) {
    if soundspace.request(first ? "first":"queue",item:item) {return}
    guard item.queueID != uri else { return }
    smartIDs.remove(item.queueID)
    radio.remove(item)
    manual.request(item,first:first,append:library.defaults.bool(forKey:"appendQueue"))
    if waitingForRadio { nextStream() } else { prepareNext(); if smartMix {fillRadio()} }
  }
  func removeQueued(_ item:LikedTrack) {
    smartIDs.remove(item.queueID)
    manual.remove(item)
    radio.remove(item)
    omitted.insert(item.queueID)
    prepareNext()
    if nextTrack == nil || suggested.count <= 1 { fillRadio() }
  }
  func moveQueued(_ id:String, to target:LikedTrack) {
    if id != target.queueID {smartIDs.remove(id)}
    if upcoming.contains(where: { $0.queueID == target.queueID }) {
      if let song = suggested.first(where: { $0.queueID == id }) { enqueue(song) }
      manual.move(id,to:target.queueID)
    } else if let song = upcoming.first(where: { $0.queueID == id }) {
      manual.remove(song)
      radio.insert(song,first:true)
      radio.move(id,to:target.queueID)
    } else { radio.move(id,to:target.queueID) }
    prepareNext()
  }
  func clearQueue() {
    smartIDs.removeAll()
    manual.replace([])
    radio.replace([])
    cycle.removeAll()
    cancelRadio()
    cancelPreparation()
  }
  // A standalone pick starts a new context. A queue click or a transport advance does not.
  func resetForSingle(_ track:LikedTrack) {
    let discarded=manual.items.filter { $0.uri != track.uri }
    omitted=Set(discarded.compactMap(\.uri))
    clearQueue()
  }

  static func spaceArtists(_ ranked:[LikedTrack],seed:LikedTrack)->[LikedTrack] {
    var pool=Array(ranked.prefix(60))
    var recent=[SongInfo.normalized(seed.song.lead)]
    var result=[LikedTrack]()
    while !pool.isEmpty && result.count<30 {
      // Preserve provider relevance, only looking ahead a few positions for variety.
      let index=pool.prefix(6).firstIndex { !recent.contains(SongInfo.normalized($0.song.lead)) } ?? 0
      let song=pool.remove(at:index)
      result.append(song)
      recent=Array(recent.suffix(1))+[SongInfo.normalized(song.song.lead)]
    }
    return result
  }
  func playQueued(_ item:LikedTrack) {
    browser.cancelPendingPlay()
    playStream(item,advance:true)
  }
  func startCollection(_ songs:[LikedTrack], at first:LikedTrack) {
    if soundspace.request("play",item:first) {return}
    guard let i = songs.firstIndex(where:{ $0.queueID == first.queueID }) else { return }
    smartIDs.removeAll()
    let kept=library.defaults.bool(forKey:"keepRequests") ? manual.explicit.filter{$0.queueID != first.queueID}:[]
    manual.replace(Array(songs.dropFirst(i+1)).filter { $0.queueID != first.queueID })
    for item in kept {manual.request(item,first:false)}
    playStream(first)
  }
  func rememberPlay(_ item:LikedTrack) {
    var song=item; song.occurrence=nil
    recent.removeAll { $0.queueID == song.queueID }
    recent.insert(song,at:0)
    recent = Array(recent.prefix(100))
    library.defaults.set(try? JSONEncoder().encode(recent),forKey:"listens.v1")
    if library.defaults.bool(forKey:"syncHistory") {library.edit([.history(recent.compactMap(SavedRecording.init))])}
  }
  func cancelRadio() {
    radioTask?.cancel()
    radioTask = nil
    waitingForRadio = false
    radioMessage = ""
  }
  var mixInterval:Int {max(1,min(10,library.defaults.object(forKey:"mixInterval") as? Int ?? 3))}
  func fillRadio() {
    guard !soundspace.following else{return}
    guard streaming, !loop, (smartMix && upcoming.count>=mixInterval && smartIDs.isEmpty) || (autoplay && upcoming.count <= 1 && suggested.count <= 2),
          radioTask == nil, let id = uri, let seed = current else { return }
    radioMessage = "Finding similar songs…"
    radioTask = Task {
      var results = [LikedTrack]()
      for attempt in 0..<2 {
        if Task.isCancelled { return }
        if attempt > 0 { try? await Task.sleep(for:.seconds(1)) }
        results = (try? await MusicAPI.shared.get(.radio(id)).songs) ?? []
        if !results.isEmpty { break }
      }
      guard !Task.isCancelled, uri == id else { return }
      @MainActor func candidates(_ list:[LikedTrack]) -> [LikedTrack] {
        let excluded = [seed] + upcoming + suggested
        var keys = Set(excluded.map(\.matchKey))
        var ids = Set(excluded.map(\.queueID)).union(omitted)
        let valid = list.filter {
          browser.allows($0) && ids.insert($0.queueID).inserted && keys.insert($0.matchKey).inserted && likes.rating($0.song,video:$0.uri) >= 0
        }
        for limit in [35,8,1,0] {
          let played = Set(recent.prefix(limit).map(\.matchKey))
          let fresh = valid.filter { !played.contains($0.matchKey) }
          if !fresh.isEmpty { return fresh }
        }
        return []
      }
      if candidates(results).isEmpty {
        let fallback = likes.items.first(where: { $0.source == "YouTube Music" && $0.uri != id && SongInfo.normalized($0.song.lead) == SongInfo.normalized(seed.song.lead) })?.uri
        if let fallback { results = (try? await MusicAPI.shared.get(.radio(fallback)).songs) ?? [] }
        if candidates(results).isEmpty, !seed.song.lead.isEmpty {
          results = (try? await MusicAPI.shared.get(.search(seed.song.lead,.song)).songs) ?? []
        }
      }
      guard !Task.isCancelled, uri == id, autoplay || smartMix, !loop else { return }
      var additions = Self.spaceArtists(candidates(results),seed:seed)
      if smartMix && smartIDs.isEmpty {
        manual.weave(additions,existing:&smartIDs,interval:mixInterval)
        additions.removeAll{smartIDs.contains($0.queueID)}
        prepareNext()
      }
      if !autoplay {radioTask=nil;radioMessage="";return}
      if suggested.isEmpty { radio.replace(additions) }
      else { for item in additions { radio.insert(item,first:false) } }
      radioTask = nil
      radioMessage = suggested.isEmpty ? "Couldn’t find more music. Try again." : ""
      if waitingForRadio {
        waitingForRadio = false
        status = ""
        if nextTrack != nil { nextStream() } else { error = radioMessage }
      }
    }
  }
  func nextStream(ended:Bool = false, failed:Bool = false) {
    if soundspace.following { if !ended && !failed {soundspace.request("next")}; return }
    if ended && repeatOne { restart(); return }
    if !ended && !failed { browser.cancelPendingPlay() }
    if loop && !failed, let current {
      cycle.removeAll { $0.queueID == current.queueID }
      cycle.append(current)
      if upcoming.isEmpty {
        if cycle.count == 1 { restart(); return }
        smartIDs.removeAll()
        manual.replace(cycle)
        if shuffle, manual.items.first?.queueID == current.queueID, let last=manual.items.last {
          manual.move(current.queueID,to:last.queueID)
        }
        cycle = []
      }
    }
    if let next = nextTrack {
      playStream(next,advance:true)
    } else if autoplay && !loop {
      waitingForRadio = true
      if !playing { status = "Finding another song…" }
      fillRadio()
    }
  }
  func restart() {
    listeningID=UUID()
    seek(0)
    if !playing && !connecting { control(.toggle) }
  }
  func cycleRepeat() {
    if !loop { control(.loop(true)) }
    else if !repeatOne { repeatOne = true }
    else { control(.loop(false)) }
  }
}
