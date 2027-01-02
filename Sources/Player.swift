import AVFoundation
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable final class Player {
  let soundspace=Soundspace()
  let styles:StyleBook
  let library:CollectionStore
  @ObservationIgnored var onNetworkReturn:(()->Void)?
  var addSelection:[SavedRecording]?
  var highlightedSong:String?
  var editingStyle=false
  private var storage:UserDefaults {library.defaults}
  static let brandRed=0xff384a
  var artworkTint = Player.brandRed
  var tintMode:String {
    get { styles.value.playerAccentMode ?? ([0xe8ba74,0xc6534d].contains(customTint) ? "art":"custom") }
    set {
      styles.value.playerAccentMode=newValue
      styles.value.playerAccentRGB=customTint
      styles.commit()
    }
  }
  var customTint = 0xc6534d
  var accent:Int {
    get { tintMode == "custom" ? customTint : tintMode == "red" || info == nil ? Self.brandRed : artworkTint }
    set {artworkTint=newValue}
  }
  var secondaryTint:Int?
  func applyArtworkTint(_ newValue:Int,secondary:Int?=nil) {
    guard let id=uri ?? info?.key else {artworkTint=newValue;secondaryTint=secondary;return}
    // Stable per recording, including tracks sharing one sleeve. Avoid process-random hashValue.
    let seed=id.utf8.reduce(UInt32(2166136261)){ ($0 ^ UInt32($1)) &* 16777619 }
    let unit=Double(seed % 997)/997
    func pigment(_ rgb:Int)->(Double,Double) {
      let c=NSColor(srgbRed:Double((rgb>>16)&255)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255,alpha:1)
      return (c.hueComponent,c.saturationComponent)
    }
    func color(_ hue:Double,_ saturation:Double,_ brightness:Double)->Int {
      let c=NSColor(hue:(hue+2).truncatingRemainder(dividingBy:1),saturation:saturation,brightness:brightness,alpha:1).usingColorSpace(.sRGB)!
      return Int(c.redComponent*255)<<16 | Int(c.greenComponent*255)<<8 | Int(c.blueComponent*255)
    }
    let (base,sat)=pigment(newValue)
    let (edge,strength)=pigment(secondary ?? newValue)
    let distance=abs(edge-base)
    let paired=strength>0.2 && min(distance,1-distance)>0.08
    let neutral=newValue==0xf07b70 || sat<0.12
    let swap=paired && seed%3==0
    let hue=neutral ? unit : (swap ? edge:base)+(unit-0.5)*0.18
    let intensity=neutral ? 0.44:min(0.68,max(0.38,(swap ? strength:sat)*0.9))
    artworkTint=color(hue,intensity,0.93+Double((seed>>12)%7)/100)
    let companion=paired && !neutral ? (swap ? base:edge):hue+(seed%2==0 ? 0.16 : -0.19)
    secondaryTint=color(companion,0.53,0.92)
  }
  @ObservationIgnored private var tintFallback:Task<Void,Never>?
  let likes: Likes
  private let lyrics:LyricDepot
  let choices:LyricChoices
  typealias ArtRequest = @MainActor (String) async -> DecodedArt?
  private let artwork:ArtRequest
  typealias Resolve = @Sendable (String) async throws -> TrackStreams
  private let resolve:Resolve
  @ObservationIgnored var trace:((Double,String)->Void)?
  @ObservationIgnored private var lastEvent=""
  private func mark(_ event:String) {
    guard let trace,event != lastEvent else { return }
    lastEvent=event;trace(ProcessInfo.processInfo.systemUptime,event)
  }
  init(library:CollectionStore?=nil,likes:Likes = Likes(),lyrics:LyricDepot = .shared,choices:LyricChoices=LyricChoices(),
       resolve:@escaping Resolve = { try await MusicStreams.shared.resolve($0) },
       artwork:@escaping ArtRequest = { await CoverStore.shared.fetch($0) }) {
    let store=library ?? CollectionStore(directory:URL.temporaryDirectory.appending(path:UUID().uuidString),defaults:likes.defaults)
    self.library=store
    let savedTint=store.defaults.object(forKey:"profileAccent") as? Int ?? 0xc6534d
    customTint=savedTint
    self.styles=StyleBook(store.defaults)
    self.styles.value.upgradeArtworkStyle()
    self.browser=Discovery(store.defaults)
    self.smartMix=store.defaults.bool(forKey:"smartMix")
    self.recent=(try? JSONDecoder().decode([LikedTrack].self,from:store.defaults.data(forKey:"listens.v1") ?? Data())) ?? []
    self.autoplay=store.defaults.object(forKey:"smartPlay") as? Bool ?? true
    self.choices=choices
    self.likes = likes
    self.lyrics = lyrics
    self.artwork = artwork; self.resolve=resolve
    volume=max(0,min(100,store.defaults.object(forKey:"playerVolume") as? Int ?? 70))
    localVolume=volume
    streamSound.configure(store.defaults)
    if let rgb=styles.value.playerAccentRGB,(0...0xffffff).contains(rgb) {customTint=rgb}
    styles.onChange={ [weak self] old,new in
      guard let self else{return}
      if new.playerAccentRGB != old.playerAccentRGB,let rgb=new.playerAccentRGB,(0...0xffffff).contains(rgb) {
        self.customTint=rgb
        self.storage.set(rgb,forKey:"profileAccent")
      }
      let a=old.options ?? LyricPreferences(),b=new.options ?? LyricPreferences()
      if a.sources != b.sources {self.sourcesChanged()}
      if a.shift != b.shift || a.words != b.words || a.lines != b.lines {self.locate()}
      if a.target != b.target || a.fallback != b.fallback || a.translateMissing != b.translateMissing ||
          old.style.reading != new.style.reading || old.style.languages != new.style.languages {
        self.prepareCompanions()
      }
    }
    if library != nil {
      if store.owner==nil && !store.defaults.bool(forKey:"collection.imported.120"),
         let old=store.defaults.data(forKey:"likedSongs.v1"),
         (try? JSONDecoder().decode([LikedTrack].self,from:old))==nil {
        store.issue="Couldn’t read the old likes. Your original data has been kept."
        likes.protectOriginal=true
        return
      }
      store.migrate(likes.items)
      guard store.available,store.owner != nil || store.defaults.bool(forKey:"collection.imported.120") else{return}
      likes.library=store
      styles.committed={ [weak store] value in store?.edit([.styles(value)]) }
      restoreLibrary()
    }
  }
  var uri: String?
  var source = "Preview"
  var streaming: Bool { source == "YouTube Music" }
  let browser:Discovery
  private var ranges: AudioRanges?
  private var stream: AVQueuePlayer?
  private var resolver: Task<Void,Never>?
  private var alternativesForPlayback = [AudioSource]()
  private var playlist: URL?
  @ObservationIgnored var resolveRendition:@Sendable (URL,Bool) async throws ->URL = { url,saver in
    try await MusicStreams.shared.audioPlaylist(url,saver:saver)
  }
  private var continuous:Bool { !storage.bool(forKey:"preferStreamEffects") }
  private var saver:Bool { storage.string(forKey:"quality")=="Data saver" }
  var playingHLS:Bool {stream != nil && ranges==nil}
  @ObservationIgnored var streamDate:()->Date = { Date() }
  @ObservationIgnored private var events:PlaybackEvents?
  @ObservationIgnored private var invalidation:Task<Void,Never>?
  @ObservationIgnored private var pausedAt:Date?
  @ObservationIgnored private var resolvingAt=ContinuousClock.now
  @ObservationIgnored private var healthySince:ContinuousClock.Instant?
  @ObservationIgnored private var renewals=0
  @ObservationIgnored private var asleep=false
  @ObservationIgnored private var onlinePath=true
  @ObservationIgnored private var needsRefresh=false
  @ObservationIgnored private var activeURL:URL?
  private var failedEnd: NSObjectProtocol?
  private var lastAdvance = ContinuousClock.now
  private var resolvedDuration = 0.0
  private var restartedForSilence=false
  private var lastRenderedFrames=0
  private var lastRenderedPosition=0.0
  private var observedSeek=0
  private var bypassTap=false

  // AVPlayer can keep advancing while a failed audio path delivers zeros.
  // Inspect decoded samples before volume or EQ, never the user's mute state.
  private func repairSilentStream(at seconds:Double)->Bool {
    guard let processor, !bypassTap, !seeking else{return false}
    let frames=processor.frames.load(ordering:.relaxed)
    if observedSeek != seekNumber || frames != lastRenderedFrames {
      observedSeek=seekNumber
      lastRenderedFrames=frames
      lastRenderedPosition=seconds
    }
    let silence=processor.zeroSeconds.load(ordering:.relaxed)
    if silence>=2.8,duration>20,seconds>duration-12,seconds>duration*0.85,
       storage.bool(forKey:"skipTail"),!soundspace.active,!repeatOne,nextTrack != nil {
      nextStream(ended:true)
      return true
    }
    let stopped=frames>0 && seconds-lastRenderedPosition>3
    // A recovered render callback must not trigger a full reconnect.
    let sustainedError=processor.sourceError.load(ordering:.relaxed) && seconds-lastRenderedPosition>0.5
    guard stopped || sustainedError || silence>=3,
          seconds>1, duration<=0 || seconds<duration-4 else{return false}
    let rewind=stopped ? seconds-lastRenderedPosition:Double(silence)
    if restartedForSilence {
      // Switch away from the range decoder if an alternate rendition
      // also drops out. Do not repeat the rewind on a natural quiet section.
      if playlist != nil {
        disconnect()
        alternativesForPlayback=[]
        status="Reconnecting…"
        startAvailableStream()
        return true
      }
      bypassTap=true
      stream?.currentItem?.audioMix=nil
      self.processor=nil
      mark("audio bypass")
      return false
    }
    restartedForSilence=true
    time=max(0,seconds-min(4,rewind))
    mark("silent stream recovery")
    if !alternativesForPlayback.isEmpty || playlist != nil {
      disconnect()
      status="Reconnecting…"
      startAvailableStream()
    } else {
      bypassTap=true
      renew("silent audio")
    }
    return true
  }
  private(set) var seekNumber = 0
  private var seeking = false
  var connecting: Bool { streaming && (wantsPlayback || waitingForRadio) && !playing }
  var current: LikedTrack?
  private var history = [LikedTrack]()
  private var ended: NSObjectProtocol?
  private var wantsPlayback = false
  var info: SongInfo?
  var cover: NSImage? {
    didSet {
      if let cover, let info {
        let saved = streaming && uri != nil ? likes.items.first(where:{ $0.uri == uri })?.song : nil
        likes.cache(cover,for:saved ?? info)
      }
    }
  }
  var manual = TrackQueue() { didSet { validateNext(); scheduleLyrics() } }
  var radio = TrackQueue() { didSet { validateNext(); scheduleLyrics() } }
  var recent:[LikedTrack]
  var cycle = [LikedTrack]()
  var radioTask: Task<Void,Never>?
  var radioMessage = ""
  var waitingForRadio = false
  var omitted = Set<String>()
  @ObservationIgnored private(set) var prepared:PreparedTrack?
  var preparingID:String? { prepared?.id }
  @ObservationIgnored private var preparationTries=0
  @ObservationIgnored private var retryAt=0.0
  @ObservationIgnored private var retryTarget=""
  @ObservationIgnored private var readyLogged=false
  @ObservationIgnored private var startedAt=0.0
  @ObservationIgnored private var immediateRequested=false
  private var counted = false
  private var failures = 0
  private var lyricsVersion = UUID()
  @ObservationIgnored private var preloads = [String:Task<Void,Never>]()
  @ObservationIgnored private var scheduleTask:Task<Void,Never>?
  private(set) var cacheHit = false
  private var unshuffled = [URL]()
  var smartIDs=Set<String>()
  func cycleShuffle(){
    guard streaming,storage.bool(forKey:"smartCycle") else {control(.shuffle(!shuffle));return}
    if !shuffle {smartMix=false;control(.shuffle(true))}
    else if !smartMix {smartMix=true}
    else {smartMix=false;control(.shuffle(false))}
  }
  func refreshSmartMix(){
    guard smartMix else{return}
    smartMix=false
    smartMix=true
  }
  var smartMix:Bool {
    didSet {
      storage.set(smartMix,forKey:"smartMix")
      if smartMix {fillRadio()}
      else {
        for item in manual.items where smartIDs.contains(item.queueID) { manual.remove(item) }
        smartIDs.removeAll()
        if !autoplay {cancelRadio()}
        prepareNext()
      }
    }
  }
  var repeatOne = false { didSet { validateNext();scheduleLyrics() } }
  var autoplay:Bool {
    didSet {
      storage.set(autoplay,forKey:"smartPlay")
      if !applyingLibrary {library.edit([.preference("smartPlay",String(autoplay))])}
      if autoplay { fillRadio() } else {
        cancelRadio()
        radio.replace([])
        validateNext()
        if !wantsPlayback { status = "" }
      }
    }
  }
  func moveLocal(_ i: Int, _ delta: Int) {
    let j = i + delta
    guard i > index, j > index, tracks.indices.contains(i), tracks.indices.contains(j) else {
      return
    }
    if shuffle,let a=unshuffled.firstIndex(of:tracks[i]),let b=unshuffled.firstIndex(of:tracks[j]) { unshuffled.swapAt(a,b) }
    tracks.swapAt(i, j)
  }
  var time = 0.0 { didSet { locate() } }
  private let displayActivity=DisplayActivity()
  func manageDisplay(){displayActivity.update(playing && storage.bool(forKey:"keepAwake"))}
  var playing = false { didSet { if playing != oldValue { scheduleLyrics();manageDisplay() } } }
  var volume = 70
  var volumeStep:Int {max(1,min(20,storage.object(forKey:"volumeStep") as? Int ?? 5))}
  private var preservedGain:Float?
  var outputGain:Float {
    if let preservedGain {return preservedGain}
    let v=Float(volume)/100
    return storage.bool(forKey:"logVolume") ? (powf(100,v)-1)/99:v
  }
  func switchCurve(_ curved:Bool){
    let level=outputGain
    storage.set(curved,forKey:"logVolume")
    let mapped=curved ? log10f(1+99*level)/2:level
    volume=level==0 ? 0:max(1,Int((mapped*100).rounded()))
    localVolume=volume
    storage.set(volume,forKey:"playerVolume")
    preservedGain=level
  }
  var shuffle = false {
    didSet {
      guard shuffle != oldValue else { return }
      let pendingSuggestions=manual.items.filter{smartIDs.contains($0.queueID)}
      for item in pendingSuggestions {manual.remove(item)}
      manual.balanced=storage.bool(forKey:"balancedQueue")
      manual.shuffled = shuffle
      if !pendingSuggestions.isEmpty {manual.weave(pendingSuggestions,existing:&smartIDs,interval:mixInterval)}
      radio.shuffled = shuffle
      if source == "Local", index+1 < tracks.count {
        let start = index+1
        if shuffle {
          unshuffled = Array(tracks[start...])
          tracks[start...].shuffle()
          if tracks[start...].elementsEqual(unshuffled), let other = tracks[start...].firstIndex(where: { $0 != tracks[start] }) {
            tracks.swapAt(start,other)
          }
        } else if !unshuffled.isEmpty {
          var remaining = Dictionary(grouping: tracks[start...], by: { $0 }).mapValues(\.count)
          let restored = unshuffled.filter { url in
            guard let count = remaining[url], count > 0 else { return false }
            remaining[url] = count - 1
            return true
          }
          if restored.count == tracks.count-start { tracks.replaceSubrange(start...,with:restored) }
        }
      }
      validateNext()
    }
  }
  var loop = false {
    didSet {
      repeatOne = false
      cycle = []
      if loop { cancelRadio() } else if streaming { fillRadio() }
    }
  }
  var error = ""
  var status = ""
  private(set) var wordTimed=false
  private(set) var companionRows=[Line]()
  private(set) var companionID=UUID()
  private(set) var missingLanguage=false
  @ObservationIgnored private var companionTask:Task<Void,Never>?
  func prepareCompanions(){
    companionTask?.cancel()
    missingLanguage=false
    companionRows=[]
    companionID=UUID()
    guard !sheet.empty else{return}
    let id=sheetID,original=sheet,options=styles.options,style=styles.style
    companionTask=Task { [weak self] in
      let rows=await VerseLayout.shared.lines(for:id,sheet:original)
      guard !Task.isCancelled,self?.sheetID==id else{return}
      let (rendered,missing)=await CompanionTranslation.resolve(rows,options:options,style:style)
      guard !Task.isCancelled,let self,sheetID==id else{return}
      companionRows=rendered
      missingLanguage=missing
      companionID=UUID()
    }
  }
  func miniLine(_ i:Int)->String {
    let line=companionRows.indices.contains(i) ? companionRows[i]:sheet.lines[i]
    let original=line.displayed(only:styles.options.romanOnly,style:styles.style).words
    let translated=line.translation.trimmingCharacters(in:.whitespacesAndNewlines)
    guard !translated.isEmpty, translated != original else{return original}
    switch storage.string(forKey:"miniReading") {
    case "Translation": return translated
    case "Paired": return original+"  ·  "+translated
    default:return original
    }
  }
  private var vocalStarts = [Double]()
  var sheet = LyricSheet() { didSet {
    vocalStarts = sheet.lines.map(\.vocalStart)
    // Keep binary search ordered on overlapping or malformed timestamps.
    for i in vocalStarts.indices where i+1 < vocalStarts.count {
      if vocalStarts[i] >= sheet.lines[i+1].time { vocalStarts[i] = sheet.lines[i].time }
    }
    sheetID=UUID()
    wordTimed=sheet.quality==3
    locate()
    prepareCompanions()
  } }
  var offset = 0.0 { didSet { locate() } }
  var tracks: [URL] = [] {didSet {if queuedLocal != nil {resetTransitions()}}}
  var index = 0
  var audio: (any FilePlayback)?
  private var queuedLocal:LocalDeck?
  private var overlap=0.0
  func resetTransitions() {
    queuedLocal?.stop()
    queuedLocal=nil
    audio?.volume=outputGain
    cancelPreparation()
  }
  var eqKey:String? {
    if streaming {return uri.map{"stream."+$0}}
    if let file=audio as? LocalDeck {return "file."+file.url.standardizedFileURL.absoluteString}
    return nil
  }
  var fx=ListeningFX() {
    didSet {
      if rememberingFX,let key=eqKey {storage.set(try? JSONEncoder().encode(fx),forKey:"fx."+key)}
      else {sessionFX=fx}
      if oldValue.speed != fx.speed {resetTransitions()}
      updateFX()
    }
  }
  private var sessionFX=ListeningFX()
  private var lastRoom=false
  var rememberingFX=false
  func rememberFX(_ on:Bool){
    guard let key=eqKey else{return}
    rememberingFX=on
    if on {storage.set(try? JSONEncoder().encode(fx),forKey:"fx."+key)}
    else {storage.removeObject(forKey:"fx."+key);fx=sessionFX}
  }
  private func restoreFX(){
    let saved=eqKey.flatMap{storage.data(forKey:"fx."+$0)}.flatMap{try? JSONDecoder().decode(ListeningFX.self,from:$0)}
    rememberingFX=saved != nil
    fx=saved ?? sessionFX
  }
  private var speed:Float {soundspace.active ? 1:Float(min(2,max(0.5,fx.speed)))}
  private func updateFX(){
    lastRoom=soundspace.active
    if let stream {
      stream.currentItem?.audioTimePitchAlgorithm=fx.keepPitch ? .timeDomain:.varispeed
      stream.defaultRate=speed
      if stream.rate>0 && stream.rate != speed {stream.rate=speed}
    }
    (audio as? LocalDeck)?.effects(fx)
    queuedLocal?.effects(fx)
  }
  func applyEffects(){
    streamSound.configure(storage,key:eqKey)
    (audio as? LocalDeck)?.configure(storage)
    queuedLocal?.configure(storage)
  }
  private func transition(_ current:any FilePlayback) {
    guard let current = current as? LocalDeck,source=="Local",!repeatOne,tracks.indices.contains(index+1) else {
      if queuedLocal != nil {resetTransitions()}
      return
    }
    let fade=storage.double(forKey:"fade")
    let remain=(current.duration-current.currentTime)/current.speed
    if queuedLocal==nil,remain>0.08,remain<fade+2,
       fade>0 || storage.object(forKey:"gapless") as? Bool != false,
       let next=try? LocalDeck(tracks[index+1],storage) {
      let key="fx.file."+next.url.standardizedFileURL.absoluteString
      let incoming=storage.data(forKey:key).flatMap{try? JSONDecoder().decode(ListeningFX.self,from:$0)} ?? sessionFX
      next.effects(incoming)
      let remaining=(current.duration-current.currentTime)/current.speed
      overlap=max(0,min(fade,remaining-0.04,current.duration/current.speed/2,next.duration/next.speed/2))
      next.volume=overlap>0 ? 0:outputGain
      if next.start(after:max(0,remaining-overlap), deadline:current.endHostTime(overlap:overlap)){ queuedLocal=next }
    }
    if let next=queuedLocal,overlap>0 {
      let ratio=Float(min(1,max(0,remain/overlap)))
      current.volume=sin(ratio * .pi/2)*outputGain
      next.volume=cos(ratio * .pi/2)*outputGain
    }
  }
  var formatLabel:String? {
    guard streaming else{return nil}
    if let rate=ranges?.averageKbps {return "AAC · about "+String(rate)+" kbps"}
    return playingHLS ? "HLS · adaptive":nil
  }
  func orderedStreams(_ result:TrackStreams)->TrackStreams {
    if storage.string(forKey:"quality")=="Standard" {
      return TrackStreams(files:result.files.sorted{abs(($0.averageKbps ?? 0)-128)<abs(($1.averageKbps ?? 0)-128)},playlist:result.playlist)
    }
    guard storage.string(forKey:"quality")=="Data saver" else{return result}
    return TrackStreams(files:result.files.reversed(),playlist:result.playlist)
  }
  @ObservationIgnored private var listeningSince:Double?
  private func measureListening(){
    let now=ProcessInfo.processInfo.systemUptime
    defer {listeningSince=playing ? now:nil}
    guard playing,let last=listeningSince,now-last<1,source != "Preview" else{return}
    pendingSeconds += now-last
    if pendingSeconds>=5 {flushListening()}
  }
  @ObservationIgnored private var pendingSeconds=0.0
  func flushListening(){
    guard pendingSeconds>0 else{return}
    storage.set(storage.double(forKey:"listeningSeconds")+pendingSeconds,forKey:"listeningSeconds")
    pendingSeconds=0
  }
  var unison = UserDefaults.standard.bool(forKey: "unison") {
    didSet {
      UserDefaults.standard.set(unison, forKey: "unison")
      scheduleLyrics()
      if online && streaming && sheet.credit != "Imported lyrics" { lookup(reset:true) }
    }
  }
  var betterLyrics = UserDefaults.standard.object(forKey:"betterLyrics") as? Bool ?? true {
    didSet { UserDefaults.standard.set(betterLyrics,forKey:"betterLyrics");sourcesChanged() }
  }
  private(set) var lyricReports=[String:String]()
  private func sourcesChanged() {
    scheduleLyrics()
    if streaming && sheet.credit != "Imported lyrics" {lookup(reset:true)}
  }
  var alternatives = [LyricSheet]()
  private(set) var pinnedLyrics=false
  private(set) var findingLyrics=false
  var sheetID = UUID()
  var online = UserDefaults.standard.bool(forKey: "online") {
    didSet {
      UserDefaults.standard.set(online, forKey: "online")
      scheduleLyrics()
      if streaming && sheet.credit != "Imported lyrics" {lookup(reset:true)}
    }
  }
  private var ticker: Task<Void, Never>?
  private var applyingLibrary=false
  func restoreLibrary() {
    guard likes.library != nil else{return}
    applyingLibrary=true
    defer {applyingLibrary=false}
    let values=library.values
    likes.project(values)
    for value in values {
      switch value {
      case .styles(var group):
        if !editingStyle {
          group.style.validate()
          group.upgradeArtworkStyle()
          for k in group.saved.keys {group.saved[k]?.validate()}
          styles.value=group
          storage.set(try? JSONEncoder().encode(group),forKey:"lyrics.styles.v1")
        }
      case .offset(let key,let n):
        storage.set(n,forKey:"timing."+key)
        if key==recordingKey {offset=n}
      case .preference(let key,let val):
        if key=="smartPlay", let enabled=Bool(val), enabled != autoplay {autoplay=enabled}
        if key=="look" {storage.set(val,forKey:key)}
        if key=="lyricsVisible",let enabled=Bool(val){storage.set(enabled,forKey:key)}
      case .history(let tracks):
        if storage.bool(forKey:"syncHistory"){recent=tracks.map(\.track)}
      default:break
      }
    }
  }
  func savePosition() {
    guard let t=current.flatMap(SavedRecording.init) else{return}
    let state=ResumePoint(song:t,seconds:time,waiting:upcoming.compactMap(SavedRecording.init))
    storage.set(try? JSONEncoder().encode(state),forKey:"lastQueue.120")
    if storage.bool(forKey:"syncResume") {library.edit([.resume(state)])}
  }
  func resumeOnLaunch(){
    guard info==nil,!playing,let mode=storage.string(forKey:"resumeMode"),mode != "Off",
      let data=storage.data(forKey:"lastQueue.120"),
      let point=try? JSONDecoder().decode(ResumePoint.self,from:data) else{return}
    restorePosition(point)
    if mode=="Continue" {
      let id=selectionID
      Task { [weak self] in
        try? await Task.sleep(for:.milliseconds(500))
        guard let self,NSApp?.isActive==true,selectionID==id,!playing,!connecting,!soundspace.active else{return}
        control(.toggle)
      }
    }
  }
  func pickupRemote(){
    guard storage.bool(forKey:"syncResume"),storage.bool(forKey:"remotePickup"),
          info==nil,!playing,!connecting,upcoming.isEmpty,!soundspace.active,
          case .resume(let point)=library.rows["resume"]?.value else{return}
    restorePosition(point)
  }
  func restorePosition(_ state:ResumePoint) {
    select("YouTube Music")
    replace(state.song.song,videoID:state.song.video)
    current=state.song.track
    time=max(0,state.seconds)
    manual.replace(state.waiting.map { var item=$0.track; item.occurrence=UUID();return item })
  }
  func detach() {
    soundspace.leave()
    companionTask?.cancel()
    onNetworkReturn=nil
    ticker?.cancel();ticker=nil;events=nil
    stop();clearQueue();select("YouTube Music")
    scheduleTask?.cancel()
    for task in preloads.values {task.cancel()}
  }
  func startClock() {
    guard ticker == nil else { return }
    events=PlaybackEvents(self)
    ticker = Task { [weak self] in
      while !Task.isCancelled && self != nil {
        self?.tick()
        try? await Task.sleep(for: .milliseconds(self?.playing == true ? 50 : (self?.connecting == true ? 20:120)))
      }
    }
  }
  private var coverTask: Task<Void, Never>?
  private var searchTask: Task<Void, Never>?
  var listeningID=UUID()
  private(set) var selectionID=UUID()
  private var preview: AVAudioPlayer?
  private var localVolume = 70
  let streamSound=StreamSound()
  var processor:StreamProcessor?
  private var revision = 0
  var duration: Double { resolvedDuration > 0 ? resolvedDuration : info?.duration ?? 0 }
  var effectiveOffset:Double {offset-styles.options.delay(wordTimed:wordTimed)}
  var lyricTime: Double { time + effectiveOffset }
  var lyricInterval:Double? {
    if ProcessInfo.processInfo.economise || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {return 1.0/30}
    return styles.options.refresh ? nil:1.0/60
  }
  private(set) var active:Int?
  func locate(at time:Double?=nil) {
    let index=lineIndex(at:time ?? lyricTime)
    if index != active { active=index }
  }
  func lineIndex(at t:Double)->Int? {
    var lo=0, hi=vocalStarts.count
    while lo < hi {
      let mid = (hi+lo)/2
      if vocalStarts[mid] <= t { lo=mid+1 } else { hi=mid }
    }
    return lo == 0 ? nil:lo-1
  }
  var playbackPosition:Double {
    guard playing,!seeking else{return time}
    if let stream,stream.timeControlStatus != .playing || (prepared?.item != nil && stream.currentItem === prepared?.item) {return time}
    let sample=stream?.currentTime().seconds ?? audio?.currentTime ?? time
    return sample.isFinite ? sample:time
  }
  var displayTime:Double {playbackPosition+effectiveOffset}
  private func scheduleLyrics() {
    scheduleTask?.cancel()
    scheduleTask = Task { [weak self] in
      try? await Task.sleep(for:.milliseconds(180))
      guard !Task.isCancelled, let self else { return }
      self.updatePreloads()
    }
  }
  private func updatePreloads() {
    validateNext()
    let candidates = upcoming.prefix(2) + (autoplay && !loop ? suggested.prefix(2) : [])
    let next = online && onlinePath && !asleep && streaming && playing && !repeatOne ? Array(candidates.prefix(2)) : []
    let include=unison,better=betterLyrics
    let order=styles.options.sources
    let suffix=String(include)+String(better)+order.active.map(\.rawValue).joined(separator:",")
    let keys = Set(next.map { $0.queueID + suffix })
    for key in preloads.keys where !keys.contains(key) { preloads.removeValue(forKey:key)?.cancel() }
    for t in next {
      let key = t.queueID + suffix
      guard let id = t.uri, preloads[key] == nil else { continue }
      preloads[key] = Task(priority:.utility) { [lyrics] in
        guard !Task.isCancelled else { return }
        for await _ in await lyrics.listen(t.song,id:id,unison:include,better:better,order:order) {
          if Task.isCancelled { return }
        }
      }
    }
  }

  // Home and Search may supply different durations for the very same video.
  // Match the recording ID first, retaining older local metadata-based ratings.
  var rating:Int {
    guard let info else { return 0 }
    if streaming, let uri, likes.items.contains(where:{ $0.uri == uri }) { return 1 }
    return likes.rating(info,video:streaming ? uri:nil)
  }
  var failedDislike:String?
  func rate(_ value: Int) {
    let prior=rating
    guard let info else { return }
    let file = source == "Local" && tracks.indices.contains(index) ? tracks[index] : nil
    var saved = info
    if streaming && value == 1 && saved.duration == 0 { saved.duration = duration.rounded(.down) }
    likes.set(saved, source: source, uri: uri, file: file, value: value, image: current?.image,
              albumID:current?.albumID,artistID:current?.artistID)
    if value == -1 && prior != -1 {
      guard rating == -1 else {failedDislike=uri ?? info.key;return}
      failedDislike=nil
      if storage.bool(forKey:"skipDisliked"),source != "Preview" {control(.next)}
    }
    if value == 1, let cover { likes.cache(cover, for: saved) }
  }
  func revisit(_ item: LikedTrack) {
    browser.cancelPendingPlay()
    if item.source == source && (streaming ? item.uri == uri && uri != nil : info?.key == item.id) {
      if !playing && !connecting { control(.toggle) }
      return
    }
    if let file = item.file {
      guard FileManager.default.fileExists(atPath: file.path) else {
        error = "The saved audio file has moved."
        return
      }
      if streaming {clearQueue()}
      if !tracks.contains(file) { tracks.append(file) }
      index = tracks.firstIndex(of: file)!
      select("Local")
      control(.toggle)
    } else if item.source == "Preview" {
      if streaming {clearQueue()}
      select("Preview", autoplay: true)
    } else if item.source == "YouTube Music" {
      playStream(item,standalone:true)
    } else {
      browser.query = item.song.title + " " + item.song.artist
      browser.submit()
    }
  }
  func select(_ name: String, autoplay: Bool = false) {
    if name != "YouTube Music" && soundspace.active { soundspace.leave("Left Soundspace for local playback.") }
    browser.cancelPendingPlay()
    stopStream()
    cancelRadio()
    cancelPreparation()
    radio.replace([])
    history.removeAll()
    resetTransitions();flushListening()
    audio?.pause()
    audio = nil
    playing = false
    error = ""
    status = ""
    source = name
    volume = localVolume
    shuffle = false
    loop = false
    replace(nil)
    if name == "Preview" {
      replace(PreviewSong.info)
      sheet = .init(lines: PreviewSong.lines, credit: "Instrumental preview · Original lyrics")
      time = autoplay ? 0 : 10.1
      if let preview {
        audio = preview
        seek(time)
        if autoplay { control(.toggle) }
      } else {
        Task {
          do {
            let data = try await Task.detached { try PreviewSong.audio() }.value
            let player = try AVAudioPlayer(data: data)
            preview = player
            if source == "Preview" {
              audio = player
              seek(time)
              if autoplay { control(.toggle) }
            }
          } catch { self.error = "Could not prepare the preview." }
        }
      }
    } else if name == "Local" && !tracks.isEmpty {
      load(index, start: false)
    }
  }

  private var recordingKey:String? { uri.map { "video." + $0 } ?? info?.key }
  private func replace(_ song:SongInfo?,videoID:String? = nil) {
    coverTask?.cancel()
    searchTask?.cancel()
    lyricsVersion = UUID()
    pinnedLyrics=false;findingLyrics=false;lyricReports=[:]
    listeningID=UUID()
    cancelFade()
    selectionID=UUID()
    cover = nil
    failedDislike=nil
    tintFallback?.cancel()
    let pending=selectionID
    tintFallback=Task { [weak self] in
      try? await Task.sleep(for:.milliseconds(550))
      guard !Task.isCancelled,let self,selectionID==pending,cover==nil else{return}
      applyArtworkTint(0xf07b70)
    }
    time = 0
    alternatives = []
    uri = videoID
    streamSound.configure(storage,key:videoID.map{"stream."+$0})
    info = song
    sheet = .init()
    cacheHit = false
    offset = 0
    guard let song, let id = recordingKey else { return }
    offset = storage.object(forKey:"timing." + id) as? Double
      ?? storage.double(forKey:"timing." + song.key)
    if source != "Preview" { lookup() }
  }

  func adjust(_ value: Double) {
    guard let id = recordingKey else { return }
    offset = min(15, max(-15, value))
    storage.set(offset, forKey: "timing." + id)
    if id.hasPrefix("video.") {library.edit([.offset(id,offset)])}
  }

  func search() {
    if pinnedLyrics,let id=uri { choices.save(nil,id:id) }
    let reset=pinnedLyrics
    pinnedLyrics=false
    lookup(force:true,reset:reset)
  }
  func rememberLyrics(_ selected:LyricSheet) {
    guard let id=uri,let song=info,selected.valid(for:song) else {return}
    choices.save(selected,id:id)
    choose(selected)
    pinnedLyrics=true
  }
  private func lookup(force:Bool=false,reset:Bool=false) {
    guard let song=info, let key=recordingKey else { return }
    searchTask?.cancel()
    let order=styles.options.sources
    let request=UUID(), include=unison, id=uri,better=betterLyrics
    lyricsVersion=request
    alternatives=[]
    pinnedLyrics=false
    lyricReports=[:]
    findingLyrics=online && streaming
    if reset || sheet.empty {sheet = .init(status:findingLyrics ? LyricSheet.loading : "")}
    let files = [lyricURL(key)] + (key == song.key ? [] : [lyricURL(song.key)])
    let sidecar = source == "Local" && tracks.indices.contains(index)
      ? tracks[index].deletingPathExtension().appendingPathExtension("lrc") : nil
    searchTask = Task {
      defer {if request==lyricsVersion {findingLyrics=false}}
      let imported:LyricSheet? = await Task.detached(priority:.userInitiated) {
        for file in files + [sidecar].compactMap({$0}) {
          guard let data=try? Data(contentsOf:file,options:.mappedIfSafe),data.count < 4_000_000,
            let text=String(data:data,encoding:.utf8) else { continue }
          let lines=Line.read(text)
          if !lines.isEmpty { return LyricSheet(lines:lines,credit:file == sidecar ? "Local LRC":"Imported lyrics") }
        }
        return nil
      }.value
      guard !Task.isCancelled, request == lyricsVersion else { return }
      if let imported { sheet=imported; return }
      guard streaming,let id else {return}
      if !force {
        let selection=await Task.detached { [choices] in choices.read(id,song:song)}.value
        guard !Task.isCancelled, request==lyricsVersion else {return}
        if let selection {sheet=selection;pinnedLyrics=true;return}
      }
      guard online else {return}
      var target=song
      if target.duration == 0 { target.duration=duration }
      // Unknown durations must not yield a timed, metadata-only match.
      // The recording-specific sources can still answer the first request.
      for attempt in 0...2 {
        if attempt > 0 {
          try? await Task.sleep(for:.seconds(attempt == 1 ? 8:25))
          guard !Task.isCancelled, request == lyricsVersion else { return }
        }
        for await result in await lyrics.listen(target,id:id,unison:include,force:force || attempt > 0,better:better,order:order) {
          guard !Task.isCancelled, request == lyricsVersion, uri == id, online else { return }
          lyricReports=result.reports
          alternatives=result.sheets.sorted{order.rank($0)>order.rank($1)}
          cacheHit=result.cached
          let best=result.best.aligned(to:result.sheets.first { $0.credit == "YouTube Music" && !$0.lines.isEmpty })
          // An explicit refresh can correct timings without changing the
          // provider or its score. Avoid bouncing between equal alternatives.
          let correction = !result.cached && best.credit==sheet.credit && best.priority==sheet.priority
          if sheet.empty || (!best.empty && (order.rank(best) > order.rank(sheet) || correction)) {
            if best.lines != sheet.lines || best.plain != sheet.plain || best.status != sheet.status || best.credit != sheet.credit {sheet=best}
          }
        }
        if sheet.status != LyricSheet.temporary { break }
      }
    }
  }
  func choose(_ lyrics: LyricSheet) {
    searchTask?.cancel()
    lyricsVersion=UUID()
    findingLyrics=false
    lyricReports=[:]
    sheet = lyrics
  }

  private func lyricURL(_ key:String)->URL {
    library.owner == nil ? LyricSheet.file(key):library.directory.appending(path:"Lyrics/"+key+".lrc")
  }
  func importLyrics() {
    guard let info else { return }
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [
      UTType(filenameExtension: "lrc")!, UTType(filenameExtension: "ttml")!, .xml,
    ]
    guard panel.runModal() == .OK, let url = panel.url, self.info == info else { return }
    guard let id=recordingKey else { return }
    let request=selectionID
    let file=lyricURL(id)
    Task {
      do {
        let lines = try await Task.detached {
          let data=try Data(contentsOf:url,options:.mappedIfSafe)
          guard data.count < 4_000_000, let text=String(data:data,encoding:.utf8) else { throw CocoaError(.fileReadCorruptFile) }
          let lines=Line.read(text)
          guard !lines.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
          try FileManager.default.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
          try data.write(to:file,options:.atomic)
          return lines
        }.value
        guard request == selectionID else { return }
        choose(.init(lines:lines,credit:"Imported lyrics"))
        error=""
      } catch { if request == selectionID { self.error="Couldn’t import timed lyrics from this file." } }
    }
  }
  func stop() {
    cancelFade()
    resetTransitions();flushListening()
    browser.cancelPendingPlay()
    cancelRadio()
    cancelPreparation()
    if streaming { disconnect(); wantsPlayback=false; cancelPreparation() } else { audio?.stop(); audio?.currentTime=0 }
    playing=false
    time=0
    status=""
  }

  @ObservationIgnored private var ramp:Task<Void,Never>?
  private var fadingOut=false
  private func cancelFade(){
    guard ramp != nil else{return}
    ramp?.cancel();ramp=nil;fadingOut=false
    stream?.volume=outputGain
    audio?.volume=outputGain
  }
  private func fade(_ out:Bool){
    ramp?.cancel()
    let selected=selectionID
    let start=stream?.volume ?? audio?.volume ?? outputGain
    let duration=max(100,min(500,storage.object(forKey:"pauseMs") as? Int ?? 200))
    fadingOut=out
    ramp=Task { [weak self] in
      for i in 1...20 {
        try? await Task.sleep(for:.milliseconds(duration/20))
        guard let self,!Task.isCancelled,self.selectionID==selected else{return}
        let v=start+((out ? 0:self.outputGain)-start)*Float(i)/20
        self.stream?.volume=v
        self.audio?.volume=v
      }
      guard let self,!Task.isCancelled else{return}
      self.ramp=nil;self.fadingOut=false
      if out && self.playing {self.performControl(.toggle)}
      self.audio?.volume=self.outputGain
      self.stream?.volume=self.outputGain
    }
  }
  func control(_ action:Control){
    if case .toggle=action,storage.bool(forKey:"fadeToggle"),!soundspace.active,queuedLocal==nil,
       (stream != nil || audio != nil) {
      if fadingOut {fade(false);return}
      if playing {fade(true);return}
      cancelFade()
      performControl(action)
      if playing || wantsPlayback {
        stream?.volume=0;audio?.volume=0
        fade(false)
      }
      return
    }
    cancelFade()
    performControl(action)
  }
  private func performControl(_ action: Control) {
    if soundspace.forward(action) {return}
    if case .volume(let requested)=action {
      preservedGain=nil
      let value=max(0,min(100,requested))
      storage.set(value,forKey:"playerVolume")
      localVolume=value
      volume=value
      if streaming {stream?.volume=outputGain}
      else {audio?.volume=outputGain}
      return
    }
    if streaming {
      switch action {
      case .next: nextStream()
      case .previous:
        if time > 3 || history.isEmpty { seek(0) }
        else if let prior = history.popLast() {
          if let current { manual.request(current,first:true) }
          playStream(prior, remember: false)
        }
      case .toggle:
        browser.cancelPendingPlay()
        if waitingForRadio && !wantsPlayback {
          cancelRadio()
          status = ""
          return
        }
        waitingForRadio = false
        if let current, !wantsPlayback && stream == nil && resolver == nil {
          let position = time
          playStream(current, remember:false)
          if position < duration { time = position }
        } else if wantsPlayback {
          wantsPlayback = false
          playing = false
          stream?.pause()
          pausedAt=streamDate()
          ranges?.setPaused(true)
          status = ""
        } else {
          wantsPlayback = true
          lastAdvance = .now
          if time >= duration && duration > 0 { seek(0) }
          let idle=pausedAt.map{streamDate().timeIntervalSince($0)} ?? 0
          pausedAt=nil
          checkPreparation()
          if stream != nil && (needsRefresh || idle>=900 || activeURL?.usable(at:streamDate())==false || stream?.currentItem?.status == .failed) {
            renewals=0
            renew("resume")
            return
          }
          ranges?.setPaused(false)
          status = stream == nil ? "Connecting…" : "Buffering…"
          stream?.play()
        }
      case .volume: break
      case .seek(let t):
        lastAdvance = .now
        time = t
        guard let stream else { return }
        seekNumber += 1
        let number = seekNumber
        seeking = true
        stream.seek(to: CMTime(seconds:t,preferredTimescale:600),toleranceBefore:.zero,toleranceAfter:.zero) { [weak self] _ in
          Task { @MainActor in
            guard let self, self.seekNumber == number else { return }
            self.seeking = false
          }
        }
        prepareNext()
      case .loop(let on): loop = on
      case .shuffle(let on): shuffle = on
      }
      return
    }
    error = ""
    guard let audio else { return }
    resetTransitions()
    switch action {
    case .toggle:
      if audio.isPlaying {
        audio.pause()
      } else {
        if time >= audio.duration { seek(0) }
        audio.volume = outputGain
        if !audio.play() { error = "Playback unavailable" }
      }
      playing = audio.isPlaying
    case .previous:
      if source == "Preview" || time > 3 || index == 0 { seek(0) } else { load(index - 1) }
    case .next:
      if source == "Preview" { seek(0) } else { advance() }
    case .seek(let t):
      seekNumber += 1
      audio.currentTime = t
      time = t
    case .volume: break
    case .loop(let on): loop = on
    case .shuffle(let on): shuffle = on
    }
  }
  func seekLyric(_ line:Line) { seek(line.vocalStart-effectiveOffset) }
  func seek(_ t: Double) { control(.seek(max(0, min(duration, t)))) }
  private func advance() {
    if index + 1 < tracks.count {
      load(index + 1)
    } else if loop {
      if shuffle { tracks.shuffle() }
      load(0)
    }
  }
  func tick() {
    if lastRoom != soundspace.active {updateFX()}
    measureListening()
    if streaming {
      guard !asleep else {return}
      guard let stream else {
        if wantsPlayback,onlinePath,resolver != nil,resolvingAt.duration(to:.now) > .seconds(14) {recover(StreamIssue.stalled)}
        return
      }
      if let item=prepared?.item,stream.currentItem === item {
        // AVQueuePlayer may switch before the end notification is delivered.
        if wantsPlayback && !seeking { finishStream() }
        return
      }
      if !wantsPlayback {return}
      if stream.currentItem?.status == .failed || stream.status == .failed {
        recover(ranges?.failure ?? stream.currentItem?.error ?? StreamIssue.decoder)
      } else if wantsPlayback {
        let seconds = stream.currentTime().seconds
        if stream.currentItem?.status == .readyToPlay && !readyLogged {
          readyLogged=true;mark("ready")
        }
        // Keep automatic stall prevention. Only override its startup wait
        // once the item has real contiguous buffered audio and a healthy rate.
        if readyLogged,!immediateRequested,!counted,!seeking,
           stream.timeControlStatus == .waitingToPlayAtSpecifiedRate,
           let ranges,ranges.openingReady,ranges.metadataReady,ranges.sufficientRate,
           bufferAhead(stream) >= min(2.0,max(0.25,duration*0.5)) {
          immediateRequested=true;stream.playImmediately(atRate:speed)
        }
        // A stream's estimated runtime is never evidence of end-of-media.
        // Prefer the container once ready, retaining the catalogue length
        // for HE-AAC streams temporarily reporting twice their actual length.
        if let item=stream.currentItem,item.status == .readyToPlay {
          let measured=item.duration.seconds
          let expected=info?.duration ?? 0
          let doubled=expected>0 && abs(measured-2*expected)<2 && ranges != nil
          // Some tapped AAC items run a silent second copy of their timeline.
          // Require corroboration from the catalogue AND the stream duration.
          let confirmed=expected>0 && resolvedDuration>0 && abs(resolvedDuration-expected)<1.5
          let end=confirmed && (doubled || !measured.isFinite || measured<=0)
            ? max(expected,resolvedDuration) : measured
          if measured.isFinite && measured>0 && !doubled && measured != resolvedDuration {
            let unknown=resolvedDuration<=0
            resolvedDuration=measured
            if unknown {refineDuration()}
          }
          if !seeking, seconds.isFinite, end.isFinite, end>0,seconds>end+0.25 {
            finishStream()
            return
          }
        }
        if seeking {
          if lastAdvance.duration(to:.now) > .seconds(7) {recover(StreamIssue.stalled)}
          return
        }
        if stream.timeControlStatus == .playing && seconds.isFinite && seconds > 0 && seconds != time {
          if repairSilentStream(at:seconds) {return}
          lastAdvance = .now
          if healthySince==nil {healthySince = .now}
          if let since=healthySince,since.duration(to:.now) > .seconds(20) {renewals=0}
          playing = true
          status = ""
          time = seconds
          if !counted, let current {
            mark("advancing")
            startedAt=ProcessInfo.processInfo.systemUptime
            counted = true
            failures = 0
            rememberPlay(current)
            fillRadio()
          }
          prepareNext()
        } else if lastAdvance.duration(to:.now) > .seconds(8) {
          recover(ranges?.failure ?? StreamIssue.stalled)
        } else if stream.timeControlStatus == .waitingToPlayAtSpecifiedRate {
          playing = false
          healthySince=nil
          mark("waiting "+(stream.reasonForWaitingToPlay?.rawValue ?? "unknown"))
          status = "Buffering…"
        }
      }
      return
    }
    guard playing else { return }
    if let audio {
      if audio.isPlaying {
        time = audio.currentTime
        transition(audio)
      } else {
        playing = false
        time = audio.duration
        if let ready=queuedLocal,tracks.indices.contains(index+1),ready.url==tracks[index+1],!repeatOne {
          queuedLocal=nil
          load(index+1,preparedFile:ready)
          return
        }
        if source == "Preview" || repeatOne {
          if loop {
            listeningID=UUID()
            seek(0)
            control(.toggle)
          }
        } else {
          advance()
        }
      }
    }
  }
  func load(_ i: Int, start: Bool = true,preparedFile:LocalDeck?=nil) {
    guard tracks.indices.contains(i) else { return }
    resetTransitions()
    audio?.stop()
    playing = false
    audio = nil
    index = i
    error = ""
    replace(nil)
    let url = tracks[i]
    do {
      let file:any FilePlayback
      if let preparedFile {file=preparedFile}
      else if LocalDeck.available,let deck=try? LocalDeck(url,storage){file=deck}
      else {file=try AVAudioPlayer(contentsOf:url)}
      audio = file
      restoreFX()
      replace(
        SongInfo(
          title: url.deletingPathExtension().lastPathComponent, artist: "Local audio", album: "",
          duration: file.duration))
      coverTask = Task {
        let asset = AVURLAsset(url: url)
        if let items = try? await asset.load(.commonMetadata),
          let artwork = items.first(where: { $0.commonKey == .commonKeyArtwork }),
          let data = try? await artwork.load(.dataValue), !Task.isCancelled
        {
          if let art=await Task.detached(operation:{ DecodedArt.decode(data,limit:960) }).value,!Task.isCancelled {
            applyArtworkTint(art.accent,secondary:art.secondary)
            cover=NSImage(cgImage:art.image,size:.zero)
          }
        }
      }
      if preparedFile != nil {
        file.volume=outputGain
        playing=true
        time=file.currentTime
      } else if start { control(.toggle) }
    } catch { self.error = "Cannot play " + url.lastPathComponent }
  }
  func openFiles() {
    let panel = NSOpenPanel()
    panel.allowsMultipleSelection = true
    panel.allowedContentTypes = [
      .audio, UTType(filenameExtension: "m3u8")!, UTType(filenameExtension: "m3u")!,
    ]
    guard panel.runModal() == .OK else { return }
    var items = [URL]()
    for url in panel.urls {
      if ["m3u", "m3u8"].contains(url.pathExtension.lowercased()) {
        guard let list = try? String(contentsOf: url, encoding: .utf8) else { continue }
        for entry in list.components(separatedBy: .newlines)
        where !entry.isEmpty && !entry.hasPrefix("#") && !entry.contains("://") {
          let file = URL(fileURLWithPath: entry, relativeTo: url.deletingLastPathComponent())
            .standardizedFileURL
          if let type = UTType(filenameExtension: file.pathExtension), type.conforms(to: .audio) {
            items.append(file)
          }
        }
      } else {
        items.append(url)
      }
    }
    guard !items.isEmpty else {
      error = "No local audio files found"
      return
    }
    tracks = items
    index = 0
    select("Local")
  }

  func save() {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = "Scarrlett.m3u8"
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do {
      try tracks.map { $0.path }.joined(separator: "\n").write(
        to: url, atomically: true, encoding: .utf8)
    } catch { self.error = error.localizedDescription }
  }
}

struct LikedTrack: Codable, Identifiable {
  let song: SongInfo
  let source: String
  let uri: String?
  let file: URL?
  var image: String? = nil
  var albumID:String? = nil
  var artistID:String? = nil
  struct Credit:Codable,Sendable,Identifiable {
    let id:String
    let name:String
  }
  var artists:[Credit]? = nil
  var occurrence:UUID?=nil
  var id:String {source=="YouTube Music" ? (uri ?? song.key):song.key}
}

@MainActor @Observable final class Likes {
  let defaults: UserDefaults
  weak var library:CollectionStore?
  var protectOriginal=false
  private var ratings=[String:Int]()
  func project(_ values:[LibraryValue]) {
    let local=items.filter{SavedRecording($0)==nil}
    var liked=[(Date,LikedTrack)]()
    ratings.removeAll()
    for value in values {
      if case let .reaction(rating,n,date)=value {
        ratings[rating.video]=n
        if n==1 {liked.append((date,rating.track))}
      }
    }
    items=liked.sorted{$0.0>$1.0}.map{$0.1}+local
    revision+=1
  }
  private(set) var items: [LikedTrack]
  private var revision = 0
  let directory: URL
  func artwork(_ song: SongInfo) -> URL {
    directory.appendingPathComponent(song.key + ".jpg")
  }
  func cache(_ image: NSImage, for song: SongInfo) {
    guard (rating(song) == 1 || items.contains(where:{$0.song.key==song.key})), !FileManager.default.fileExists(atPath: artwork(song).path) else {
      return
    }
    let thumb = NSImage(size: NSSize(width: 160, height: 160))
    thumb.lockFocus()
    image.draw(in: NSRect(x: 0, y: 0, width: 160, height: 160))
    thumb.unlockFocus()
    guard let tiff = thumb.tiffRepresentation,
      let data = NSBitmapImageRep(data: tiff)?.representation(
        using: .jpeg, properties: [.compressionFactor: 0.85])
    else { return }
    do {
      try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
      try data.write(to: artwork(song), options: .atomic)
      revision += 1
    } catch { NSLog("Could not save liked artwork") }
  }
  func thumbnail(_ song: SongInfo) -> NSImage? {
    _ = revision
    return NSImage(contentsOf: artwork(song))
  }
  init(
    _ storage: UserDefaults = .standard,
    directory: URL = URL.applicationSupportDirectory.appending(path: "Scarrlett/Covers")
  ) {
    self.directory = directory
    defaults = storage
    items =
      (try? JSONDecoder().decode(
        [LikedTrack].self, from: storage.data(forKey: "likedSongs.v1") ?? Data())) ?? []
  }
  func rating(_ song: SongInfo,video:String?=nil) -> Int {
    _ = revision
    if let video,let library {
      if let n=ratings[video] {return n}
      if library.rows["reaction."+video] != nil {return 0}
      return min(0,defaults.integer(forKey:"reaction."+song.key))
    }
    return defaults.integer(forKey: "reaction." + song.key)
  }
  func set(_ song: SongInfo, source: String, uri: String?, file: URL?, value: Int, image: String? = nil, albumID:String? = nil, artistID:String? = nil) {
    guard !protectOriginal else{return}
    let new=LikedTrack(song:song,source:source,uri:uri,file:file,image:image,albumID:albumID,artistID:artistID)
    if let record=SavedRecording(new),let library {
      let key="reaction."+record.video
      guard value==0 ? library.edit([],remove:[key]):library.edit([.reaction(record,value,Date())]) else{return}
      ratings[record.video]=value
    }
    if value != 1 { try? FileManager.default.removeItem(at: artwork(song)) }
    items.removeAll { $0.id == new.id }
    if value == 1 { items.insert(.init(song: song, source: source, uri: uri, file: file, image: image, albumID:albumID, artistID:artistID), at: 0) }
    defaults.set(try? JSONEncoder().encode(items), forKey: "likedSongs.v1")
    if library==nil || SavedRecording(new)==nil {defaults.set(value, forKey: "reaction." + song.key)}
    revision += 1
  }
  func remove(_ item: LikedTrack) {
    set(item.song, source: item.source, uri: item.uri, file: nil, value: 0)
  }
}

extension Player {
  private func checkPreparation() {
    guard let candidate=prepared,!candidate.usable(at:streamDate()) else {return}
    mark("discard stale preparation")
    cancelPreparation()
    preparationTries=0;retryAt=0
  }

  private func reconcileHandoff() {
    // A wake or route change can arrive in the short interval between
    // AVQueuePlayer crossing the boundary and the next clock observation.
    if let item=prepared?.item,stream?.currentItem === item {finishStream()}
  }
  func powerChanged(waking:Bool) {
    reconcileHandoff()
    if waking {onNetworkReturn?()}
    asleep = !waking
    guard streaming else {return}
    cancelPreparation()
    if !waking {
      for task in preloads.values {task.cancel()}
      preloads.removeAll()
      return
    }
    resetConnection()
  }

  func networkChanged(available:Bool) {
    reconcileHandoff()
    if available {onNetworkReturn?()}
    onlinePath=available
    guard streaming else {return}
    cancelPreparation()
    if available {resetConnection()}
    else {
      scheduleLyrics()
      if wantsPlayback && !playing {status="Waiting for network…"}
    }
  }

  private func resetConnection() {
    invalidation=Task {await MusicStreams.shared.invalidate()}
    preparationTries=0;retryAt=0
    needsRefresh=true
    guard !asleep,onlinePath,let id=uri else {return}
    if sheet.empty && online {lookup(force:true)}
    scheduleLyrics()
    guard wantsPlayback else {return}
    if stream?.timeControlStatus == .playing,playing,activeURL?.usable(at:streamDate()) != false {
      lastAdvance = .now
      return
    }
    mark("connection restored "+id)
    renewals=0
    renew("connection")
  }

  private func disconnect(keepingQueue:Bool=false) {
    cancelPreparation()
    revision += 1
    seekNumber += 1
    seeking = false
    resolver?.cancel()
    resolver = nil
    if let ended { NotificationCenter.default.removeObserver(ended) }
    if let failedEnd { NotificationCenter.default.removeObserver(failedEnd) }
    ended = nil
    failedEnd = nil
    if !keepingQueue { stream?.pause();stream?.removeAllItems() }
    processor=nil
    lastRenderedFrames=0;lastRenderedPosition=0
    stream = nil
    ranges?.cancel()
    ranges = nil
    activeURL=nil;healthySince=nil
    playing = false
  }

  private func stopStream(keepingQueue:Bool=false) {
    disconnect(keepingQueue:keepingQueue)
    current = nil
    cancelPreparation()
    alternativesForPlayback = []
    playlist = nil
    resolvedDuration = 0
    restartedForSilence=false;bypassTap=false
    renewals=0;needsRefresh=false;pausedAt=nil
    wantsPlayback = false
    status = ""
  }

  private func failStream(_ issue: Error) {
    if let uri { omitted.insert(uri) }
    let skip = !counted && wantsPlayback && failures < 3 && (nextTrack != nil || (autoplay && !loop))
    disconnect()
    wantsPlayback = false
    status = ""
    error = issue.localizedDescription
    if skip {
      failures += 1
      nextStream(failed:true)
    }
  }

  func playStream(_ track: LikedTrack, remember: Bool = true, advance:Bool = false, standalone:Bool = false) {
    guard let id = track.uri, id.wholeMatch(of: /[A-Za-z0-9_-]{11}/) != nil else {
      error = "Missing recording ID. Search again."
      return
    }
    if soundspace.request("play",item:track) {return}
    if !advance { browser.cancelPendingPlay() }
    if remember, let current, current.queueID != track.queueID {
      history.append(current)
      if history.count > 100 { history.removeFirst() }
    }
    if !streaming { select("YouTube Music") }
    mark("select "+id)
    checkPreparation()
    let warm=prepared.flatMap { $0.id == id && $0.request == selectionID ? $0:nil }
    let engine=stream
    let queued=warm?.item.flatMap { item -> AVQueuePlayer? in
      guard let engine,engine.items().contains(where:{$0 === item}),item.status != .failed else { return nil }
      return engine
    }
    if let warm {
      prepared=nil; warm.worker?.cancel(); warm.photoTask?.cancel()
      warm.loader?.promote()
    }
    if let queued,queued.currentItem !== warm?.item {
      queued.pause()
      queued.advanceToNextItem()
    }
    cancelPreparation()
    cancelRadio()
    if !advance {
      failures = 0
      if standalone { resetForSingle(track) }
      else {
        omitted.removeAll()
        radio.replace([])
        cycle.removeAll()
      }
    }
    counted = false
    stopStream(keepingQueue:queued != nil)
    preparationTries=0;retryAt=0
    mark(queued != nil ? "queued":warm?.loader != nil ? "bytes reused":warm != nil ? "lookup reused":"cold")
    smartIDs.remove(track.queueID)
    manual.remove(track)
    radio.remove(track)
    replace(track.song,videoID:id)
    current = track
    restoreFX()
    error = ""
    wantsPlayback = true
    status = "Connecting…"
    mark("metadata")
    if let art=warm?.photo {
      applyArtworkTint(art.accent,secondary:art.secondary);cover=NSImage(cgImage:art.image,size:.zero)
    }
    let selection=selectionID
    let savedCover=likes.artwork(likes.items.first(where:{$0.uri == id})?.song ?? track.song)
    coverTask = Task {
      if cover == nil,let art=await Task.detached(operation:{
        guard let data=try? Data(contentsOf:savedCover) else { return nil as DecodedArt? }
        return DecodedArt.decode(data,limit:960)
      }).value,!Task.isCancelled,uri == id,selectionID == selection {
        applyArtworkTint(art.accent,secondary:art.secondary)
        cover=NSImage(cgImage:art.image,size:.zero)
      }
      for address in [track.image, "https://i.ytimg.com/vi/\(id)/hqdefault.jpg"].compactMap({ $0 }) {
        guard !Task.isCancelled, let url = URL(string:address), url.scheme == "https" else { return }
        if let art=await artwork(address),!Task.isCancelled,uri == id,selectionID == selection {
          applyArtworkTint(art.accent,secondary:art.secondary)
          cover=NSImage(cgImage:art.image,size:.zero)
          return
        }
      }
    }

    if let warm,let data=warm.streams {
      alternativesForPlayback=data.files;playlist=data.playlist
      startAvailableStream(warm:warm,engine:queued)
    } else { resolveStream(id,inherited:warm?.lookup) }
  }
  private func resolveStream(_ id:String,inherited:Task<TrackStreams,Error>?=nil) {
    let version=revision
    guard onlinePath,!asleep else {status="Waiting for network…";return}
    resolvingAt = .now
    mark("lookup")
    resolver=Task {
      do {
        await invalidation?.value
        try Task.checkCancellation()
        let result:TrackStreams
        if let inherited {
          do {result=try await inherited.value}
          catch {
            try Task.checkCancellation()
            guard version==revision,uri==id else {return}
            mark("retry direct")
            result=try await resolve(id)
          }
        } else {result=try await resolve(id)}
        guard version==revision,uri==id,!Task.isCancelled else { return }
        resolver=nil
        mark("resolved")
        needsRefresh=false
        alternativesForPlayback=orderedStreams(result).files
        playlist=result.playlist
        startAvailableStream()
      } catch {
        guard version==revision,!Task.isCancelled else { return }
        resolver=nil
        if case StreamIssue.unavailable=error { failStream(error) }
        else { recover(error) }
      }
    }
  }

  private func renew(_ reason:String) {
    guard let id=uri else {return}
    mark("refresh "+reason)
    disconnect()
    alternativesForPlayback=[];playlist=nil
    if wantsPlayback {status="Reconnecting…"}
    resolveStream(id)
  }

  private func recover(_ issue:Error) {
    mark("recovery")
    if !onlinePath || asleep {
      disconnect()
      needsRefresh=true
      status=wantsPlayback ? "Waiting for network…":""
      return
    }
    let expired:Bool
    if case let StreamIssue.media(code)=issue {
      expired=[401,403,410].contains(code)
    } else {expired=activeURL?.usable(at:streamDate())==false}
    let stalled:Bool
    if case StreamIssue.stalled=issue {stalled=true} else {stalled=issue is URLError}
    if ranges==nil,playlist==nil,!alternativesForPlayback.isEmpty {
      disconnect()
      status="Switching audio source…"
      startAvailableStream()
    } else if renewals==0 && (expired || needsRefresh || stalled) {
      renewals+=1
      if expired || needsRefresh {invalidation=Task {await MusicStreams.shared.invalidate()}}
      renew(expired ? "expired":"stalled")
    } else if !expired && (!alternativesForPlayback.isEmpty || playlist != nil) {
      disconnect()
      if wantsPlayback {status="Reconnecting…"}
      startAvailableStream()
    } else if renewals==0,uri != nil {
      renewals+=1
      renew("source")
    } else {failStream(issue)}
  }

  private func startAvailableStream(warm:PreparedTrack?=nil,engine:AVQueuePlayer?=nil) {
    let version = revision
    if let master=playlist,continuous || alternativesForPlayback.isEmpty {
      playlist=nil
      guard master.usable(at:streamDate()) else {recover(StreamIssue.media(410));return}
      activeURL=master
      if let rendition=warm?.rendition,let item=warm?.item,let engine,engine.currentItem === item {
        activeURL=rendition
        beginStream(item,engine:engine)
        return
      }
      resolvingAt = .now
      resolver=Task {
        do {
          let url:URL
          if let cached=warm?.rendition {url=cached}
          else {url=try await resolveRendition(master,saver)}
          guard revision==version,!Task.isCancelled else{return}
          resolver=nil
          activeURL=url
          mark("continuous audio")
          beginStream(AVPlayerItem(url:url))
        } catch {
          guard revision==version,!Task.isCancelled else{return}
          recover(error)
        }
      }
    } else if !alternativesForPlayback.isEmpty {
      let source = alternativesForPlayback.removeFirst()
      guard source.url.usable(at:streamDate()) else {recover(StreamIssue.media(410));return}
      activeURL=source.url
      if source.duration.isFinite && source.duration > 0 { resolvedDuration = source.duration }
      mark("source "+String(source.duration)+" bytes "+String(source.length))
      let loader=warm?.loader ?? AudioRanges(source)
      ranges=loader
      if loader.openingReady { mark("opening cached") }
      loader.onFirstBytes={ [weak self] in self?.mark("first bytes") }
      loader.onRetry={ [weak self] in self?.mark("range retry") }
      loader.warm()
      if let engine,let item=warm?.item,engine.currentItem === item {
        processor=warm?.processor
        beginStream(item,engine:engine)
      } else {
        let item=loader.item()
        // Never replace the audio mix on a playing item. Track loading can
        // finish much later than startup on a slow range request.
        let fx=bypassTap ? nil:StreamProcessor(streamSound,recovering:restartedForSilence)
        resolvingAt = .now
        resolver=Task { [weak self] in
          await fx?.attach(item)
          guard let self,!Task.isCancelled,revision==version,ranges === loader else{return}
          resolver=nil
          processor=fx
          beginStream(item)
        }
      }
    } else {
      failStream(StreamIssue.missingAudio)
    }
  }

  private func finishStream() {
    guard wantsPlayback, !seeking else { return }
    let crossed=prepared?.item.map { stream?.currentItem === $0 } ?? false
    mark(crossed ? "automatic advance":"end observed")
    mark("boundary")
    if !crossed { stream?.pause() }
    playing = false
    wantsPlayback = false
    status = ""
    time = duration
    nextStream(ended:true)
  }

  private func refineDuration() {
    guard online,!pinnedLyrics,info?.duration == 0,resolvedDuration > 0,
          sheet.credit != "Imported lyrics",sheet.quality < 2 else { return }
    lookup()
  }

  private func beginStream(_ item: AVPlayerItem,engine:AVQueuePlayer?=nil) {
    refineDuration()
    let version = revision
    item.preferredForwardBufferDuration = 45
    // Prefer the actual container duration. Do not truncate a song to a
    // rounded catalogue value or to an estimated end timestamp.
    let player=engine ?? AVQueuePlayer(items:[item])
    player.actionAtItemEnd = .pause
    readyLogged=false; immediateRequested=false
    player.volume = outputGain
    stream = player
    updateFX()
    let center = NotificationCenter.default
    ended = center.addObserver(forName:AVPlayerItem.didPlayToEndTimeNotification,
                                object:item,queue:.main) { [weak self] _ in
      Task { @MainActor in
        guard let self, self.revision == version else { return }
        // An end notification can lead the automatic queue switch by a
        // run-loop turn. Allow that switch to finish without pausing it.
        if let staged=self.prepared?.item, self.stream?.currentItem !== staged {
          for _ in 0..<12 {
            try? await Task.sleep(for:.milliseconds(5))
            guard self.revision==version, self.wantsPlayback, !self.seeking else { return }
            if self.stream?.currentItem === staged { break }
          }
        }
        guard self.revision == version else { return }
        self.finishStream()
      }
    }
    failedEnd = center.addObserver(forName:AVPlayerItem.failedToPlayToEndTimeNotification,
                                   object:item,queue:.main) { [weak self] _ in
      Task { @MainActor in
        guard let self, self.revision == version else { return }
        self.recover(self.ranges?.failure ?? StreamIssue.stalled)
      }
    }
    lastAdvance = .now
    if time > 0 { seek(time) }
    if wantsPlayback {
      status = "Buffering…"
      if player.rate == 0 {
        if ranges?.openingReady == true && ranges?.metadataReady == true && item.status == .readyToPlay && bufferAhead(player)>0.3 {
          immediateRequested=true;player.playImmediately(atRate:speed)
        } else { player.play() }
      }
    }
  }

}

extension Player {
  var secondsBuffered:Double {
    guard let stream else{return 0}
    return bufferAhead(stream)
  }
  private func bufferAhead(_ engine:AVPlayer)->Double {
    let t=engine.currentTime().seconds
    guard t.isFinite else { return 0 }
    return engine.currentItem?.loadedTimeRanges.compactMap { value ->Double? in
      let r=value.timeRangeValue
      return r.start.seconds <= t+0.06 && r.end.seconds>t ? r.end.seconds-t:nil
    }.max() ?? 0
  }
  private func validateNext() {
    if repeatOne || prepared?.id != nextTrack?.uri { cancelPreparation() }
  }
  func cancelPreparation() {
    guard let old=prepared else { return }
    prepared=nil
    if let item=old.item,let stream {
      stream.actionAtItemEnd = .pause
      if stream.currentItem !== item && stream.items().contains(where:{$0 === item}) { stream.remove(item) }
    }
    old.cancel()
  }
  func prepareNext() {
    guard !soundspace.following else{return}
    validateNext()
    guard onlinePath,!asleep,wantsPlayback,playing,!seeking,!repeatOne,let stream,let next=nextTrack,let id=next.uri else { return }
    let now=ProcessInfo.processInfo.systemUptime
    let nearEnd=duration>0 && duration-time<10
    if retryTarget != id { retryTarget=id;preparationTries=0;retryAt=0 }
    if let candidate=prepared {
      if !candidate.usable(at:streamDate()) {failedPreparation(candidate)}
      return
    }
    guard preparationTries<3,now>=retryAt,nearEnd || (now-startedAt>=0.28 && (bufferAhead(stream)>1.25 || stream.currentItem?.isPlaybackLikelyToKeepUp == true || now-startedAt>1.5)) else { return }
    mark("prepare "+id)
    let candidate=PreparedTrack(id,request:selectionID,created:streamDate(),resolve:resolve)
    prepared=candidate
    candidate.worker=Task(priority:.utility) { [weak self,weak candidate] in
      guard let candidate else { return }
      do {
        let resolved=try await candidate.lookup.value
        guard let self,self.prepared === candidate,self.selectionID==candidate.request,!Task.isCancelled else { return }
        let streams=self.orderedStreams(resolved)
        candidate.streams=streams
        guard candidate.usable(at:self.streamDate()) else {self.failedPreparation(candidate);return}
        if let master=streams.playlist,self.continuous || streams.files.isEmpty {
          let url=try await self.resolveRendition(master,self.saver)
          guard self.prepared === candidate,self.selectionID==candidate.request,!Task.isCancelled else{return}
          candidate.rendition=url
          let item=AVPlayerItem(url:url)
          item.preferredForwardBufferDuration=6
          if self.storage.object(forKey:"gapless") as? Bool != false,let engine=self.stream,engine.canInsert(item,after:engine.currentItem) {
            candidate.item=item
            engine.actionAtItemEnd = .advance
            engine.insert(item,after:engine.currentItem)
            self.mark("staged continuous audio")
          }
          return
        }
        guard let source=streams.files.first else { return }
        let loader=AudioRanges(source,speculative:true)
        candidate.loader=loader
        try await loader.confirmOpening()
        guard self.prepared === candidate,self.selectionID==candidate.request,self.nextTrack?.uri==id,!Task.isCancelled else { return }
        self.mark("prepared bytes")
        if let path=next.image {
          candidate.photoTask=Task(priority:.utility) { [weak candidate] in
            let photo=await CoverStore.shared.fetch(path,pixels:320)
            if !Task.isCancelled { candidate?.photo=photo }
          }
        }
        let item=loader.item()
        item.preferredForwardBufferDuration=3
        if self.storage.object(forKey:"gapless") as? Bool != false,let engine=self.stream,engine.canInsert(item,after:engine.currentItem) {
          let fx=StreamProcessor(self.streamSound)
          await fx.attach(item)
          guard !Task.isCancelled,self.prepared === candidate,self.stream === engine,
                self.selectionID==candidate.request,engine.canInsert(item,after:engine.currentItem) else{return}
          candidate.processor=fx
          candidate.item=item
          engine.actionAtItemEnd = .advance
          engine.insert(item,after:engine.currentItem)
          self.mark("staged")
        }
      } catch { self?.failedPreparation(candidate) }
    }
  }
  private func failedPreparation(_ candidate:PreparedTrack) {
    guard prepared === candidate else { return }
    preparationTries+=1
    retryAt=ProcessInfo.processInfo.systemUptime+Double(preparationTries)*1.5
    mark("prepare retry")
    cancelPreparation()
  }
}

@MainActor protocol FilePlayback:AnyObject {
  var isPlaying:Bool {get}
  var duration:Double {get}
  var currentTime:Double {get set}
  var volume:Float {get set}
  func play()->Bool
  func pause()
  func stop()
}
extension AVAudioPlayer:FilePlayback {}

// Each local deck has an independent gain stage so overlapping tracks can fade.
@MainActor final class LocalDeck:FilePlayback {
  // AVAudioPlayerNode raises an Objective-C exception if the component
  // registrar is unavailable. Check before creating any graph nodes.
  static var available:Bool {
    var description=AudioComponentDescription(componentType:kAudioUnitType_Effect,componentSubType:kAudioUnitSubType_NBandEQ,componentManufacturer:kAudioUnitManufacturer_Apple,componentFlags:0,componentFlagsMask:0)
    return AudioComponentFindNext(nil,&description) != nil
  }
  let url:URL
  private let engine=AVAudioEngine()
  private let node=AVAudioPlayerNode()
  private let pitchUnit=AVAudioUnitTimePitch()
  private let space=AVAudioUnitReverb()
  private let lows=AVAudioUnitEQ(numberOfBands:1)
  private var spaceName=""
  private(set) var speed=1.0
  func effects(_ fx:ListeningFX){
    speed=min(2,max(0.5,fx.speed))
    pitchUnit.rate=Float(speed)
    let cents=Double(fx.transpose)*100+(fx.keepPitch ? 0:1200*log2(speed))
    pitchUnit.pitch=Float(max(-2400,min(2400,cents)))
    pitchUnit.bypass=speed==1 && cents==0
    if fx.reverb>0,spaceName != fx.room {
      spaceName=fx.room
      space.loadFactoryPreset(["Studio":.smallRoom,"Hall":.largeHall,"Cathedral":.cathedral][fx.room] ?? .mediumRoom)
    }
    space.wetDryMix=Float(fx.reverb)
    space.bypass=fx.reverb==0
    lows.bands[0].gain=Float(fx.bass)*0.09
    lows.globalGain = -lows.bands[0].gain
    lows.bypass=fx.bass==0
  }
  private let eq=AVAudioUnitEQ(numberOfBands:10)
  private let file:AVAudioFile
  private var base=0.0
  private var gain:Float=0
  private var normalized=false
  private var measuring=false
  private var adjustment:Float=0
  private var generation=UUID()
  private(set) var isPlaying=false
  var volume:Float {get{node.volume} set{node.volume=newValue}}
  var duration:Double {Double(file.length)/file.processingFormat.sampleRate}
  var currentTime:Double {
    get {
      guard isPlaying,let time=node.lastRenderTime,let elapsed=node.playerTime(forNodeTime:time) else{return base}
      return min(duration,base+max(0,Double(elapsed.sampleTime)/elapsed.sampleRate))
    }
    set {
      let resume=isPlaying
      stop()
      base=min(duration,max(0,newValue))
      if resume {_=play()}
    }
  }
  init(_ url:URL,_ defaults:UserDefaults)throws {
    self.url=url
    file=try AVAudioFile(forReading:url)
    let format=file.processingFormat
    guard file.length>0,file.length<Int64(UInt32.max),format.channelCount<=2 else {throw CocoaError(.fileReadUnsupportedScheme)}
    engine.attach(node);engine.attach(eq)
    engine.connect(node,to:eq,format:format)
    engine.attach(pitchUnit);engine.attach(lows);engine.attach(space)
    pitchUnit.bypass=true;space.bypass=true;lows.bypass=true
    lows.bands[0].filterType = .lowShelf
    lows.bands[0].frequency=130
    lows.bands[0].bypass=false
    engine.connect(eq,to:lows,format:format)
    engine.connect(lows,to:pitchUnit,format:format)
    engine.connect(pitchUnit,to:space,format:format)
    engine.connect(space,to:engine.mainMixerNode,format:format)
    for (index,band) in eq.bands.enumerated(){
      band.filterType = .parametric
      band.frequency=min(ToneCurve.hz[index],Float(format.sampleRate)*0.42)
      band.bandwidth=1.6
      band.bypass=false
    }
    configure(defaults)
    #if CHECK141
    // Offline regression harness measures decoded signal before muting the test output.
    engine.mainMixerNode.outputVolume = 0
    let fileID = url.lastPathComponent
    eq.installTap(onBus:0,bufferSize:512,format:nil) { @Sendable buffer, stamp in
      Signal141.capture(fileID,buffer,stamp)
    }
    #endif
    engine.prepare()
  }
  func configure(_ d:UserDefaults){
    let curve=ToneCurve(d,key:"file."+url.standardizedFileURL.absoluteString)
    node.pan=Float(min(100,max(-100,d.integer(forKey:"balance"))))/100
    let legacy=curve.bands.isEmpty
    let off=d.bool(forKey:"eqDisabled")
    for (i,band) in eq.bands.enumerated(){
      let old=legacy && i<3
      let hz:Float=old ? [100,1000,8000][i]:ToneCurve.hz[i]
      band.frequency=min(hz,Float(file.processingFormat.sampleRate)*0.42)
      band.bandwidth=old ? 1.6:1
      let gain=old ? d.integer(forKey:["bass","mid","treble"][i]):(legacy ? 0:curve.bands[i])
      band.gain=off ? 0:Float(min(12,max(-12,gain)))
      band.bypass=band.gain==0
    }
    adjustment=legacy ? max(0,eq.bands.map(\.gain).max() ?? 0):(off ? 0:Float(-curve.trim))
    normalized=d.bool(forKey:"normalize")
    applyGain()
    if normalized && !measuring {
      measuring=true
      let path=url
      Task { [weak self] in
        let gain=await Task.detached(priority:.utility){Self.level(path)}.value
        self?.gain=gain;self?.applyGain()
      }
    }
  }
  private func applyGain(){eq.globalGain=(normalized ? gain:0)-adjustment}
  nonisolated static func level(_ url:URL)->Float {
    guard let file=try? AVAudioFile(forReading:url),
          let buffer=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:8192) else{return 0}
    var energy=0.0,peak:Float=0,count=0
    for i in 0..<32 {
      file.framePosition=file.length*Int64(i)/32
      guard (try? file.read(into:buffer)) != nil,let channels=buffer.floatChannelData else{break}
      for c in 0..<Int(buffer.format.channelCount) {
        for j in 0..<Int(buffer.frameLength) {
          let v=channels[c][j]
          energy+=Double(v*v);peak=max(peak,abs(v));count+=1
        }
      }
    }
    guard count>0,energy>0,peak>0 else{return 0}
    return max(-18,min(6,-18-10*log10(Float(energy/Double(count))),-1-20*log10(peak)))
  }
  func play()->Bool {start(after:0)}
  // Use the outgoing node's timeline. A render callback can be several
  // buffers ahead of wall time, and starting a second engine takes time.
  func endHostTime(overlap: Double) -> UInt64? {
    guard isPlaying, let stamp = node.lastRenderTime, stamp.isHostTimeValid,
          let elapsed = node.playerTime(forNodeTime:stamp), elapsed.sampleRate > 0 else { return nil }
    let left = (duration - base - Double(elapsed.sampleTime) / elapsed.sampleRate)/speed - overlap
    guard left > 0 else { return nil }
    return stamp.hostTime + AVAudioTime.hostTime(forSeconds:left)
  }
  func start(after delay:Double, deadline:UInt64? = nil)->Bool {
    guard !isPlaying else{return true}
    let frame=Int64(base*file.processingFormat.sampleRate)
    guard frame<file.length else{return false}
    do {try engine.start()} catch {return false}
    let token=UUID()
    generation=token
    node.scheduleSegment(file,startingFrame:frame,frameCount:UInt32(file.length-frame),at:nil,completionCallbackType:.dataPlayedBack){[weak self] _ in
      Task {@MainActor in
        guard let self,self.generation==token else{return}
        self.isPlaying=false;self.base=self.duration
      }
    }
    isPlaying=true
    if let deadline, deadline > mach_absolute_time() {
      node.play(at:AVAudioTime(hostTime:deadline))
    } else if deadline == nil && delay>0 {
      node.play(at:AVAudioTime(hostTime:mach_absolute_time()+AVAudioTime.hostTime(forSeconds:delay)))
    }
    else {node.play()}
    return true
  }
  func pause(){let t=currentTime;stop();base=t}
  func stop(){
    generation=UUID();isPlaying=false;base=0
    node.stop();engine.stop()
  }
}

import MediaToolbox
import Synchronization

// One settings snapshot per render block. No UserDefaults or UI work on the audio thread.
final class StreamSound:Sendable {
  let stereo=Atomic<Int>(0)
  let settings=Atomic<UInt64>(0x0c0c0c00)
  func configure(_ d:UserDefaults,key:String?=nil) {
    let pan=max(-100,min(100,d.integer(forKey:"balance")))
    let mode=d.bool(forKey:"mono") ? 4:max(0,min(3,d.integer(forKey:"crossfeed")))
    stereo.store(mode*256+pan,ordering:.relaxed)
    var bits:UInt64=d.bool(forKey:"streamNormalize") ? 1:0
    bits |= UInt64(max(0,min(6,d.integer(forKey:"streamBoost")))) << 1
    let curve=ToneCurve(d,key:key)
    if !d.bool(forKey:"eqDisabled"),!curve.bands.isEmpty,curve.trim != 0 || curve.bands.contains(where:{$0 != 0}) {
      bits |= UInt64(1)<<63 | UInt64(curve.trim+12)<<58
      for (i,v) in curve.bands.enumerated(){bits |= UInt64(v+12)<<(8+5*i)}
      settings.store(bits,ordering:.relaxed)
      return
    }
    for (i,key) in ["bass","mid","treble"].enumerated() {
      let db=d.bool(forKey:"eqDisabled") || !curve.bands.isEmpty ? 0:max(-12,min(12,d.integer(forKey:key)))
      bits |= UInt64(db+12) << (8+i*8)
    }
    settings.store(bits,ordering:.relaxed)
  }
}

private struct ChannelFilter {
  var low:Float=0,high:Float=0
  var filters=Array(repeating:PeakBand(),count:10)
  mutating func clearBands(){for i in filters.indices {filters[i]=PeakBand()}}
  mutating func configure(_ bits:UInt64,_ rate:Float) {
    for i in 0..<10 {
      let db=Int((bits>>(8+i*5))&31)-12
      filters[i].tune(db,ToneCurve.hz[i],rate)
    }
  }
}

// Each queued track has its own filter history, level estimate and meters.
final class StreamProcessor: @unchecked Sendable {
  let sound:StreamSound
  let frames=Atomic<Int>(0)
  let sourceError=Atomic<Bool>(false)
  let zeroSeconds=Atomic<Float>(0)
  private var bleedL:Float=0,bleedR:Float=0
  private var pan:Float=0,mono:Float=0,cross:Float=0
  private var heardAudio=false
  let input=Atomic<Float>(0)
  let output=Atomic<Float>(0)
  let peak=Atomic<Float>(0)
  private var left=ChannelFilter(),right=ChannelFilter()
  private var channels=0
  private var rate:Float=48000,lo:Float=0,hi:Float=0
  private var renderedSettings:UInt64?
  private var average:Float=0,weight:Float=0
  private var bass:Float=1,mid:Float=1,treble:Float=1
  init(_ sound:StreamSound,recovering:Bool=false){self.sound=sound;heardAudio=recovering}
  func prepare(_ f:AudioStreamBasicDescription) {
    channels=0
    guard f.mFormatID==kAudioFormatLinearPCM,f.mFormatFlags & kAudioFormatFlagIsFloat != 0,
          f.mBitsPerChannel==32,(1...2).contains(f.mChannelsPerFrame),f.mSampleRate>0 else{return}
    channels=Int(f.mChannelsPerFrame)
    rate=Float(f.mSampleRate)
    lo=1-exp(-2*Float.pi*240/rate)
    hi=1-exp(-2*Float.pi*3600/rate)
    reset()
  }
  func reset(){
    renderedSettings=nil
    bleedL=0;bleedR=0;pan=0;mono=0;cross=0
    left=ChannelFilter();right=ChannelFilter()
    average=0;weight=0;bass=1;mid=1;treble=1
    zeroSeconds.store(0,ordering:.relaxed)
    sourceError.store(false,ordering:.relaxed)
  }
  func render(_ list:UnsafeMutableAudioBufferListPointer,_ n:Int) {
    guard n>0,channels>0,list.count==1 || list.count==channels else{return}
    sourceError.store(false,ordering:.relaxed)
    let step=list.count==1 ? channels:1
    let count=n*step
    guard Int(list[0].mDataByteSize)>=count*4,let a=list[0].mData?.assumingMemoryBound(to:Float.self) else{return}
    var b=a
    if channels==2 {
      if step==2 {b=a+1}
      else {
        guard Int(list[1].mDataByteSize)>=n*4,let second=list[1].mData?.assumingMemoryBound(to:Float.self) else{return}
        b=second
      }
    }
    let bits=sound.settings.load(ordering:.relaxed)
    var energy:Float=0,blockPeak:Float=0
    for i in 0..<n {
      let x=a[i*step],y=b[i*step]
      blockPeak=max(blockPeak,abs(x),abs(y))
      energy += x*x+y*y
    }
    energy /= Float(2*n)
    let span=Float(n)/rate
    if energy>1e-10 {
      heardAudio=true
      zeroSeconds.store(0,ordering:.relaxed)
    } else if heardAudio {
      zeroSeconds.store(zeroSeconds.load(ordering:.relaxed)+span,ordering:.relaxed)
    }
    if energy>0.00001 {
      let alpha=1-exp(-span/5)
      average += alpha*(energy-average)
      weight += alpha*(1-weight)
    }
    // Unity gain requires no per-sample filtering or buffer writes.
    let routing=sound.stereo.load(ordering:.relaxed)
    let mode=(routing+128)/256
    let targetPan=Float(routing-mode*256)/100
    let targetCross=mode==4 ? 0:Float(mode)*0.09
    let targetMono:Float=mode==4 ? 1:0
    if bits>>63==0,let previous=renderedSettings,previous>>63 != 0 {
      left.clearBands();right.clearBands();renderedSettings=nil
    }
    if routing==0 && abs(pan)+cross+mono<0.0001 && bits==0x0c0c0c00 && abs(bass-1)+abs(mid-1)+abs(treble-1)<0.001 {
      let alpha=1-exp(-span/0.35)
      let level=input.load(ordering:.relaxed)
      let next=level+(energy-level)*alpha
      input.store(next,ordering:.relaxed)
      output.store(next,ordering:.relaxed)
      peak.store(max(peak.load(ordering:.relaxed),blockPeak),ordering:.relaxed)
      frames.wrappingAdd(n,ordering:.relaxed)
      return
    }
    // Gated RMS target -18 dBFS. Limit correction and ramp changes over time.
    let norm:Float=bits&1==1 && weight>0.04 ? min(2,max(0.35,0.12589/sqrt(max(average/weight,0.000001)))):1
    let boost=Float((bits>>1)&7)
    func target(_ shift:Int)->Float {norm*pow(10,(Float((bits>>shift)&255)-12+boost)/20)}
    let advanced=bits>>63 != 0
    if advanced && renderedSettings != bits {left.configure(bits,rate);right.configure(bits,rate)}
    renderedSettings=bits
    let trim=norm*powf(10,(Float((bits>>58)&31)-12+boost)/20)
    let l=advanced ? trim:target(8),m=advanced ? trim:target(16),h=advanced ? trim:target(24)
    let smooth:Float=1-exp(-1/(rate*(bits&1==1 ? 0.35:0.025)))
    var sum:Float=0,maximum:Float=0
    func filter(_ x:Float,_ state:inout ChannelFilter)->Float {
      state.low += lo*(x-state.low)
      state.high += hi*(x-state.high)
      var v=state.low*bass+(state.high-state.low)*mid+(x-state.high)*treble
      if advanced {for i in 0..<10 {v=state.filters[i].tick(v)}}
      // Soft knee above -1.5 dBFS. No lookahead or added playback delay.
      let over=abs(v)-0.84
      if over<=0 {return v}
      return copysignf(0.84+0.14*tanhf(over/0.14),v)
    }
    for i in 0..<n {
      bass += smooth*(l-bass);mid += smooth*(m-mid);treble += smooth*(h-treble)
      let j=i*step
      var x=filter(a[j],&left),y=channels==2 ? filter(b[j],&right):x
      if channels==2 {
        pan += smooth*(targetPan-pan)
        cross += smooth*(targetCross-cross)
        mono += smooth*(targetMono-mono)
        bleedL += lo*(x-bleedL);bleedR += lo*(y-bleedR)
        let common=(x+y)*0.5
        x=(x+mono*(common-x)+cross*(bleedR-bleedL))*(1-max(0,pan))
        y=(y+mono*(common-y)+cross*(bleedL-bleedR))*(1+min(0,pan))
        x=min(1,max(-1,x));y=min(1,max(-1,y))
      }
      a[j]=x
      if channels==2 {b[j]=y}
      sum += x*x+y*y
      maximum=max(maximum,abs(x),abs(y))
    }
    let alpha=1-exp(-span/0.35)
    input.store(input.load(ordering:.relaxed)*(1-alpha)+energy*alpha,ordering:.relaxed)
    output.store(output.load(ordering:.relaxed)*(1-alpha)+sum/Float(2*n)*alpha,ordering:.relaxed)
    peak.store(max(peak.load(ordering:.relaxed),maximum),ordering:.relaxed)
    frames.wrappingAdd(n,ordering:.relaxed)
  }
  @MainActor func attach(_ item:AVPlayerItem) async {
    guard let track=try? await item.asset.loadTracks(withMediaType:.audio).first,!Task.isCancelled else{return}
    var callbacks=MTAudioProcessingTapCallbacks(version:0,clientInfo:Unmanaged.passUnretained(self).toOpaque(),init:{_,info,storage in
      storage.pointee=Unmanaged<StreamProcessor>.fromOpaque(info!).retain().toOpaque()
    },finalize:{tap in
      Unmanaged<StreamProcessor>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release()
    },prepare:{tap,_,format in
      Unmanaged<StreamProcessor>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue().prepare(format.pointee)
    },unprepare:nil,process:{tap,n,_,buffers,written,flags in
      written.pointee=0
      let processor=Unmanaged<StreamProcessor>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
      guard MTAudioProcessingTapGetSourceAudio(tap,n,buffers,flags,nil,written)==noErr else{
        processor.sourceError.store(true,ordering:.relaxed)
        return
      }
      if flags.pointee & kMTAudioProcessingTapFlag_StartOfStream != 0 {processor.reset()}
      processor.render(UnsafeMutableAudioBufferListPointer(buffers),written.pointee)
    })
    var tap:MTAudioProcessingTap?
    guard MTAudioProcessingTapCreate(nil,&callbacks,kMTAudioProcessingTapCreationFlag_PreEffects,&tap)==noErr,let tap else{return}
    let params=AVMutableAudioMixInputParameters(track:track)
    params.audioTapProcessor=tap
    let mix=AVMutableAudioMix()
    mix.inputParameters=[params]
    item.audioMix=mix
  }
}

struct ToneCurve {
  static let hz:[Float]=[31,62,125,250,500,1000,2000,4000,8000,16000]
  let bands:[Int]
  let trim:Int
  init(_ d:UserDefaults,key:String?=nil) {
    let saved=key.flatMap{d.array(forKey:"trackEQ."+$0) as? [Int]}
    let global=d.array(forKey:"eq10") as? [Int] ?? []
    let raw=(saved?.count==10 ? saved:nil) ?? global
    bands=raw.count==10 ? raw.map{min(12,max(-12,$0))} : []
    let pre=max(-12,min(12,d.integer(forKey:"preamp10")))
    let reserve=max(0,bands.max() ?? 0)
    trim=d.bool(forKey:"allowPeakBoost") ? pre:min(pre,-reserve)
  }
}

// Each channel owns its delay registers. Coefficients change only on a
// parameter update. Overall gain follows the existing smoothed gain ramp.
private struct PeakBand {
  var b0:Float=1,b1:Float=0,b2:Float=0,a2:Float=0
  var z1:Float=0,z2:Float=0
  var gain=0
  mutating func tune(_ db:Int,_ hz:Float,_ rate:Float) {
    guard gain != db else{return}
    gain=db
    let w=2*Float.pi*min(hz/rate,0.42)
    let alpha=sin(w)/2.828427
    let a=powf(10,Float(db)/40)
    let inv=1/(1+alpha/a)
    b0=(1+alpha*a)*inv
    b1 = -2*cos(w)*inv
    b2=(1-alpha*a)*inv
    a2=(1-alpha/a)*inv
    if db==0 {z1=0;z2=0}
  }
  mutating func tick(_ x:Float)->Float {
    if gain==0 {return x}
    let y=b0*x+z1
    z1=b1*(x-y)+z2
    z2=b2*x-a2*y
    return y
  }
}

private final class DisplayActivity {
  private var token:NSObjectProtocol?
  func update(_ active:Bool) {
    if active,token==nil {token=ProcessInfo.processInfo.beginActivity(options:.idleDisplaySleepDisabled,reason:"Scarrlett lyrics")}
    if !active,let token {ProcessInfo.processInfo.endActivity(token);self.token=nil}
  }
  deinit {update(false)}
}

struct ListeningFX:Codable,Equatable {
  var speed=1.0
  var keepPitch=true
  var transpose=0
  var reverb=0.0
  var room="Room"
  var bass=0.0
}
