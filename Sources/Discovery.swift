import SwiftUI

enum Destination: String, CaseIterable {
  case home = "Home", explore = "Explore", player = "Now Playing", library = "Library", soundspace = "Soundspace"
  var symbol: String {
    switch self {
    case .home: "house.fill"
    case .explore: "safari.fill"
    case .player: "music.note"
    case .library: "books.vertical.fill"
    case .soundspace: "person.2.fill"
    }
  }
}

enum LibrarySection: String, CaseIterable {
  case liked = "Liked Songs", playlists = "Playlists", albums = "Albums"
  case artists = "Artists", saved = "Saved Playlists"

  var symbol: String {
    switch self {
    case .liked: "heart.fill"
    case .playlists: "music.note.list"
    case .albums: "square.stack.fill"
    case .artists: "person.2.fill"
    case .saved: "bookmark.fill"
    }
  }

  var pinKind: Kind? {
    switch self {
    case .liked, .playlists: nil
    case .albums: .album
    case .artists: .artist
    case .saved: .playlist
    }
  }
}

struct Shelf: Identifiable {
  let title:String
  var cards:[MusicCard]
  var id:String { title }
  init(_ title:String, _ cards:[MusicCard]) {
    self.title = title
    self.cards = cards.unique
  }
}
enum Detail {
  case search(String), category(String), collection(MusicCard), all(Shelf)
  var title:String {
    switch self {
    case .search(let q), .category(let q): q
    case .collection(let card):card.title
    case .all(let shelf):shelf.title
    }
  }
}
@Observable @MainActor final class Page:Identifiable {
  let id = UUID()
  let detail:Detail
  var sections = [Shelf]()
  var selectedKind:Kind?
  var selectedSong:String?
  var topSong:String?
  var local:[MusicCard]=[]
  var artist:MusicCard?
  var portrait:String?
  @ObservationIgnored private var portraitTask:Task<Void,Never>?
  var popular:[MusicCard]=[]
  var loaded=false
  private var request=UUID()
  var isSearch:Bool { if case .search = detail { true } else { false } }
  static func ranked(_ hits:[MusicCard],query:String)->[MusicCard] {
    let q=SongInfo.normalized(query)
    guard !q.isEmpty else{return hits}
    // Preserve the provider order for ties and plain titles.
    let combined=hits.filter{card in
      let title=SongInfo.normalized(card.title)
      return (card.credits.map(\.title)+[card.subtitle]).contains { name in
        let artist=SongInfo.normalized(name)
        return !artist.isEmpty && (title+artist==q || artist+title==q)
      }
    }
    return (combined+hits).unique
  }
  var artistFirst=false
  func enrich(_ song:MusicCard?,query:String) async {
    let candidates=sections.first(where:{$0.cards.first?.kind == .artist})?.cards ?? []
    let exact=candidates.filter{$0.title.localizedCaseInsensitiveCompare(query) == .orderedSame}
    let credit=song?.credits.first
    let id=credit?.id ?? song?.track?.artistID
    if exact.count==1 && song?.title.localizedCaseInsensitiveCompare(query) != .orderedSame {
      artist=exact[0];artistFirst=true
    } else if let id {
      artist=candidates.first{$0.id==id} ?? credit ?? song.map{MusicCard(id:id,kind:.artist,title:$0.subtitle,subtitle:"Artist",image:nil)}
    }
    guard !Task.isCancelled,let profile=artist else{return}
    if profile.image == nil, let match=try? await MusicAPI.shared.get(.search(profile.title,.artist)).first(where:{$0.id == profile.id}), !Task.isCancelled {
      artist=match
    }
    guard !Task.isCancelled,let results=try? await MusicAPI.shared.get(.collection(profile.id),parent:profile),!Task.isCancelled else{return}
    let seen=Set(sections.flatMap{$0.cards.map(\.id)})
    popular=Array(results.filter{$0.kind == .song && !seen.contains($0.id) && ($0.track?.artistID == profile.id || $0.credits.contains(where:{$0.id == profile.id}))}.prefix(8))
    if artistFirst,!popular.isEmpty,!sections.contains(where:{$0.cards.first?.kind == .song}) {
      sections.insert(Shelf("Songs",popular),at:0)
      popular=[]
    }
  }
  private func expandAlbums(_ profile:MusicCard, token:UUID) async {
    do {
      let albums = try await MusicAPI.shared.albums(for:profile.id)
      guard !albums.isEmpty, request == token, !Task.isCancelled else { return }
      if let i = sections.firstIndex(where: { $0.cards.first?.kind == .album }) {
        sections[i] = Shelf(Kind.album.rawValue, albums + sections[i].cards)
      } else {
        sections.append(Shelf(Kind.album.rawValue,albums))
      }
    } catch {
      if request == token && !Task.isCancelled { problem = true }
    }
  }
  var fetching = true
  var problem = false
  init(_ detail:Detail) { self.detail = detail }
  func load() async {
    let token=UUID()
    request=token
    artist=nil;popular=[];artistFirst=false
    if isSearch {sections=local.isEmpty ? []:[Shelf("Songs",local)]}
    fetching = true
    problem = false
    defer { if request == token { fetching = false; loaded = !Task.isCancelled && !problem } }
    switch detail {
    case .all(let shelf): sections = [shelf]
    case .collection(let card):
      portraitTask?.cancel()
      portraitTask=Task { @MainActor [weak self] in
        guard card.kind == .artist,card.image==nil,
          let hits=try? await MusicAPI.shared.get(.search(card.title,.artist)),
          !Task.isCancelled,self?.request==token else{return}
        self?.portrait=hits.first{$0.id==card.id}?.image
      }
      defer {if Task.isCancelled && request==token {portraitTask?.cancel()}}
      do {
        let results = try await MusicAPI.shared.get(.collection(card.id),parent:card)
        if Task.isCancelled { return }
        sections = Kind.allCases.compactMap { type in
          let list = results.only(type)
          return list.isEmpty ? nil : Shelf(type.rawValue,list)
        }
        if card.kind == .artist { await expandAlbums(card,token:token) }
      } catch { problem = true }
    case .category(let q):
      if let curated = try? await MusicAPI.shared.category(q), !curated.isEmpty {
        sections = [Kind.playlist,.album,.song,.artist].compactMap { type in
          let list = curated.only(type)
          return list.isEmpty ? nil : Shelf(type.rawValue,list)
        }
      } else if !Task.isCancelled {
        await search(q + " music", types:[.playlist,.album,.song])
      }
    case .search(let q):
      await search(q, types:Kind.allCases)
      guard !Task.isCancelled else {return}
      fetching=false
      await enrich(sections.first(where:{$0.cards.first?.kind == .song})?.cards.first,query:q)
      if artistFirst, let artist, request == token { await expandAlbums(artist,token:token) }
    }
  }
  private func search(_ q:String, types:[Kind]) async {
      await withTaskGroup(of:(Kind,[MusicCard]?).self) { group in
        for type in types {
          group.addTask { (type,try? await MusicAPI.shared.get(.search(q,type))) }
        }
        var matches = [Kind:[MusicCard]]()
        if !local.isEmpty {matches[.song]=local}
        for await (type,hits) in group {
          if Task.isCancelled { return }
          guard let hits else { problem = true; continue }
          if type == .song, isSearch {
            matches[type] = Self.ranked(hits+local,query:q)
          } else {matches[type] = hits}
          sections = types.compactMap { type in
            guard let hits = matches[type], !hits.isEmpty else { return nil }
            return Shelf(type.rawValue,hits)
          }
        }
      }
  }
}

@MainActor @Observable final class Discovery {
  var homeAlbumID:String?
  var homeScroll=ScrollPosition(edge:.top)
  var exploreScroll=ScrollPosition(edge:.top)
  var tab = Destination.home
  var now = false
  private(set) var librarySection = LibrarySection.liked
  private(set) var playlistID: UUID?

  func closePlaylist() { playlistID = nil }

  func showLibrary(_ section: LibrarySection, playlist: UUID? = nil) {
    select(.library)
    path.removeAll()
    librarySection = section
    playlistID = section == .playlists ? playlist : nil
  }
  private var paths=[Destination:[Page]]()
  private(set) var visited:Set<Destination>=[.home]
  var path:[Page] {
    get { paths[tab] ?? [] }
    set { paths[tab]=newValue }
  }
  var query = ""
  var showingSuggestions = false
  var suggestions = [MusicCard]()
  private var artistHits = [MusicCard]()
  var suggesting = false
  var suggestionFailed = false
  let defaults:UserDefaults
  init(_ storage:UserDefaults = .standard) {
    defaults=storage
    if let data=storage.data(forKey:"home.mix.v1"),
       let tracks=try? JSONDecoder().decode([LikedTrack].self,from:data) {
      personal=tracks.prefix(32).map(MusicCard.recording)
    }
    region=storage.string(forKey:"chartRegion") ?? "MY"
    hidden=Set(storage.stringArray(forKey:"hiddenDiscovery") ?? [])
    searches=storage.stringArray(forKey:"recentSearches.v1") ?? []
  }
  var hidden:Set<String> {didSet {defaults.set(hidden.sorted(),forKey:"hiddenDiscovery")}}
  var region:String {didSet {defaults.set(region,forKey:"chartRegion")}}
  func allows(_ song:LikedTrack)->Bool {
    !hidden.contains("Song · "+song.matchKey) && !hidden.contains("Artist · "+SongInfo.normalized(song.song.lead))
  }
  func visible(_ shelves:[Shelf],home:Bool)->[Shelf] {
    // Skip per-track normalization and temporary arrays for unfiltered libraries.
    if hidden.isEmpty { return shelves }
    let filterCards = hidden.contains { $0.hasPrefix("Song · ") || $0.hasPrefix("Artist · ") }
    return shelves.compactMap { shelf in
      if home && hidden.contains("Home · "+shelf.title) {return nil}
      if !filterCards { return shelf }
      let cards=shelf.cards.filter { card in
        if let t=card.track {return allows(t)}
        return !hidden.contains("Artist · "+SongInfo.normalized(card.kind == .artist ? card.title:card.subtitle))
      }
      if shelf.cards.isEmpty && shelf.title=="Made for You" {return shelf}
      return cards.isEmpty ? nil:Shelf(shelf.title,cards)
    }
  }
  private var chartRequest=UUID()
  var searches:[String] {
    didSet { defaults.set(searches,forKey:"recentSearches.v1") }
  }
  var home = [MusicCard]()
  var explore = [MusicCard]()
  var global = [MusicCard]()
  var malaysia = [MusicCard]()
  var personal = [MusicCard]()
  var artist = [MusicCard]()
  var loading = false
  var chartLoading = false
  var playbackRequest:Task<Void,Never>?
  var playLoading:String?
  private var suggestTask:Task<Void,Never>?
  var active:Destination { now ? .player : tab }
  var term:String { query.trimmingCharacters(in:.whitespacesAndNewlines) }

  func returnHome() {
    select(.home)
    path.removeAll()
    query=""
    homeScroll.scrollTo(edge:.top)
  }
  func select(_ value: Destination) {
    showingSuggestions = false
    if value == .player { now = true; return }
    if tab == value && !now {
      if tab == .library && path.isEmpty { playlistID = nil }
      path.removeAll()
    }
    now = false
    if !visited.contains(value) { visited.insert(value) }
    tab = value
  }
  func openCredit(_ kind:Kind, title:String, id:String?, track:LikedTrack?) {
    if let id, id.hasPrefix(kind == .artist ? "UC":"MPRE") {
      let artist = kind == .artist
      push(.collection(.init(id:id,kind:kind,title:title,
        subtitle:artist ? "Artist":track?.song.artist ?? "",image:artist ? nil:track?.image)))
    } else {
      push(.search(title))
      path.last?.selectedKind=kind
    }
  }
  func push(_ detail: Detail) {
    showingSuggestions = false
    now = false
    var stack=path
    if stack.count >= 8 { stack.removeFirst() }
    stack.append(Page(detail))
    path=stack
  }
  func back() {
    if showingSuggestions { showingSuggestions = false }
    else if now { now = false }
    else if path.popLast() != nil {
      if let previous = path.last, case .search(let q) = previous.detail { query = q }
    } else if tab == .library && playlistID != nil {
      playlistID = nil
    } else { tab = .home }
  }
  func record(_ q:String) {
    searches.removeAll { $0.localizedCaseInsensitiveCompare(q) == .orderedSame }
    searches = [q] + searches.prefix(14)
  }
  func submit() {
    let q = term
    guard !q.isEmpty else { return }
    record(q)
    suggestTask?.cancel()
    push(.search(q))
  }
  func knownPortrait(for id:String?)->String? {
    guard let id,!id.isEmpty else{return nil}
    for page in path.reversed() {
      if case .collection(let card)=page.detail,card.kind == .artist,card.id==id,
         let image=card.image ?? page.portrait {return image}
      if page.artist?.id==id,let image=page.artist?.image {return image}
    }
    return artistHits.first{$0.id==id}?.image
  }
  var suggestedArtists:[MusicCard] {
    guard let song=visible([Shelf("Suggestions",suggestions)],home:false).first?.cards.first else{return []}
    var artists=song.credits
    if artists.isEmpty, let track=song.track,let id=track.artistID,!track.song.lead.isEmpty {
      artists=[MusicCard(id:id,kind:.artist,title:track.song.lead,subtitle:"Artist",image:nil)]
    }
    artists=artists.map { credit in artistHits.first{$0.id==credit.id && $0.image != nil} ?? credit }
    return visible([Shelf("Artists",artists)],home:false).first?.cards ?? []
  }
  func suggest() {
    suggestTask?.cancel()
    let text = term
    artistHits=[]
    suggestions = []
    suggesting = !text.isEmpty
    suggestionFailed = false
    guard suggesting else { return }
    suggestTask = Task {
      try? await Task.sleep(for:.milliseconds(300))
      guard !Task.isCancelled else { return }
      do {
        let hits = try await MusicAPI.shared.get(.search(text,.song))
        guard !Task.isCancelled, term == text else { return }
        suggestions = Array(Page.ranked(hits,query:text).prefix(5))
        suggesting=false
        if suggestedArtists.contains(where:{$0.image==nil}),
           let matches=try? await MusicAPI.shared.get(.search(text,.artist)),!Task.isCancelled,term==text {
          artistHits=matches
        }
        return
      } catch {
        if Task.isCancelled { return }
        suggestionFailed = true
      }
      suggesting = false
    }
  }
  func discover() async {
    guard !loading else { return }
    loading = true
    defer { loading = false }
    await withTaskGroup(of:(Feed,[MusicCard]).self) { group in
      for feed in [Feed.home,.explore] {
        group.addTask { (feed,(try? await MusicAPI.shared.get(feed)) ?? []) }
      }
      for await (feed,cards) in group where !cards.isEmpty {
        if feed == .home { home = cards } else { explore = cards }
      }
    }
  }
  func charts() async {
    let request=UUID(); chartRequest=request
    chartLoading = true
    defer { if chartRequest==request {chartLoading=false} }
    let country=region
    async let my = MusicAPI.shared.get(.chart(country))
    async let world = MusicAPI.shared.get(.chart("ZZ"))
    if let next=try? await my,chartRequest==request,!next.isEmpty { malaysia=next }
    if let next=try? await world,chartRequest==request,!next.isEmpty { global=next }
  }
  private var firstMixPending=true
  private var mixRequest=UUID()
  func personalise(_ seed:LikedTrack?) async {
    let request=UUID()
    mixRequest=request
    defer { if mixRequest==request {firstMixPending=false} }
    guard let seed,let id=seed.uri else {
      personal=[]; artist=[]
      defaults.removeObject(forKey:"home.mix.v1")
      return
    }
    if !firstMixPending {try? await Task.sleep(for:.milliseconds(900))}
    guard !Task.isCancelled,mixRequest==request else{return}
    async let related=relatedCards(seed.artistID)
    let fresh=(try? await MusicAPI.shared.get(.radio(id))) ?? []
    guard !Task.isCancelled,mixRequest==request else{return}
    let next=fresh.filter{$0.id != id}
    if !next.isEmpty {
      personal=next
      let tracks=Array(next.songs.filter{$0.file==nil && $0.uri != nil}.prefix(32))
      if !tracks.isEmpty,let data=try? JSONEncoder().encode(tracks) {
        defaults.set(data,forKey:"home.mix.v1")
      }
    }
    firstMixPending=false
    let more=await related
    guard !Task.isCancelled,mixRequest==request else{return}
    if !more.isEmpty {artist=more}
  }
  private func relatedCards(_ id:String?) async -> [MusicCard] {
    guard let id else{return []}
    return (try? await MusicAPI.shared.get(.collection(id))) ?? []
  }
  func homeSections(_ recent:[LikedTrack],hasLikedSeed:Bool=false) -> [Shelf] {
    let history = recent.prefix(24).map(MusicCard.recording)
    let prior = Set(history.map(\.id))
    let familiar = history + history.compactMap(\.album)
    let fresh = personal.filter { !prior.contains($0.id) }
    let picks = home.only(.song)
    let trending = explore.only(.song)
    let releases = explore.only(.album)
    let albums = fresh.compactMap(\.album) + artist.only(.album) + picks.compactMap(\.album)
    let more = (home.only(.playlist) + artist.only(.playlist)).unique
    let discovery = fresh.isEmpty ? Array(trending.dropFirst(20)) : Array(fresh.dropFirst(22))
    let instant = (Array(fresh.prefix(4)) + picks + Array(trending.prefix(6))).unique
    return [
      Shelf("Quick Picks",Array(instant.prefix(18))),
      Shelf("Listen Again",familiar),
      Shelf("Made for You",Array(fresh.dropFirst(4).prefix(18))),
      Shelf("Recommended Albums",albums.isEmpty ? releases : albums),
      Shelf("Discover New Music",Array(discovery.prefix(18))),
      Shelf("Trending Now",trending),
      Shelf("New Releases",releases),
      Shelf("Similar Artists",artist.only(.artist)),
      Shelf("Recommended Playlists",more)
    ].filter { !$0.cards.isEmpty || ($0.title=="Made for You" && firstMixPending && (recent.first?.uri != nil || (recent.isEmpty && hasLikedSeed))) }
  }
  var exploreSections:[Shelf] {
    let releases = explore.only(.album)
    let trending = explore.only(.song)
    return [
      Shelf("Trending Now",trending),
      Shelf((Locale.current.localizedString(forRegionCode:region) ?? region)+" Charts",malaysia.only(.playlist)),
      Shelf("Global Charts",global.only(.playlist)),
      Shelf("New Releases",releases),
      Shelf("Trending Artists",malaysia.only(.artist)+global.only(.artist)),
      Shelf("Popular Albums",trending.compactMap(\.album)),
      Shelf("Featured Playlists",home.only(.playlist)),
      Shelf("Discover New Music",Array(home.only(.song).reversed()))
    ].filter { !$0.cards.isEmpty }
  }
  func open(_ card:MusicCard, player:Player) {
    if let t = card.track { play([t],at:t,player:player) }
    else { push(.collection(card)) }
  }
  func cancelPendingPlay() {
    playbackRequest?.cancel()
    playbackRequest = nil
    playLoading = nil
  }
  func play(_ songs:[LikedTrack],at first:LikedTrack,player:Player) {
    cancelPendingPlay()
    if songs.count == 1 { player.revisit(first) }
    else { player.startCollection(songs,at:first) }
  }
  func playCard(_ card:MusicCard, player:Player) {
    if card.track != nil { open(card,player:player); return }
    playbackRequest?.cancel()
    playLoading = card.id
    playbackRequest = Task {
      let songs = try? await MusicAPI.shared.get(.collection(card.id),parent:card).songs
      guard !Task.isCancelled, playLoading == card.id else { return }
      playLoading = nil
      playbackRequest = nil
      if let songs, let first = songs.first { player.startCollection(songs,at:first) }
      else { player.error = "No playable songs found in \(card.title)." }
    }
  }
}

