import SwiftUI

struct CoverThumb:View {
  let path:String?
  let size:CGFloat
  var round = false
  @State private var image:NSImage?
  var body:some View {
    ZStack {
      Color.white.opacity(0.085)
      if let image { Image(nsImage:image).resizable().scaledToFill().transition(.opacity) }
      else { Image(systemName:round ? "person.fill" : "music.note").foregroundStyle(.secondary) }
    }.frame(width:size,height:size)
      .clipShape(.rect(cornerRadius:round ? size/2 : min(13,size*0.15)))
      .task(id:path) {
        image = nil
        let result = await CoverStore.shared.load(path,pixels:size <= 54 ? 104 : size <= 110 ? 208 : size <= 165 ? 256:512)
        if !Task.isCancelled { image = result }
      }.onDisappear {image=nil}
  }
}

struct AddActions:View {
  let p:Player
  let track:LikedTrack
  var body:some View {
    PlaylistAction(player:p,track:track)
    Menu("Hide from recommendations") {
      Button("Hide song"){p.hideDiscovery("Song · "+track.matchKey)}
      Button("Hide artist"){p.hideDiscovery("Artist · "+SongInfo.normalized(track.song.lead))}
    }
    Button("Play Next",systemImage:"text.insert") { p.enqueue(track,first:true) }
    Button("Add to Queue",systemImage:"text.append") { p.enqueue(track) }
      .disabled(p.upcoming.contains { $0.queueID == track.queueID })
    if let id = track.artistID {
      Button("Go to Artist",systemImage:"person") {
        p.browser.push(.collection(.init(id:id,kind:.artist,title:track.song.lead,subtitle:"Artist",image:nil)))
      }
    }
    if let album = MusicCard.recording(track).album {
      Button("Go to Album",systemImage:"square.stack") { p.browser.push(.collection(album)) }
    }
  }
}
struct SongCell:View {
  let p:Player
  let card:MusicCard
  var context = [LikedTrack]()
  var condensed = false
  var browse: (() -> Void)?
  @AppStorage("doublePlay") private var doublePlay=false

  @State private var hover = false
  var body:some View {
    HStack(spacing:8) {
      Button {
        if let browse {browse();return}
        if doublePlay,let event=NSApp.currentEvent,event.type == .leftMouseUp,event.clickCount<2 {
          p.highlightedSong=card.id
          return
        }
        p.highlightedSong=nil
        if let t = card.track, !context.isEmpty { p.browser.play(context,at:t,player:p) }
        else { p.browser.open(card,player:p) }
      } label: {
        HStack(spacing:12) {
          CoverThumb(path:card.image,size:condensed ? 46:50)
            .overlay {
              if (hover && browse==nil) || p.uri == card.id {
                Image(systemName:hover ? "play.fill":"waveform").font(.headline)
                  .frame(width:32,height:32).background(.black.opacity(0.56),in:.circle)
              }
            }
          VStack(alignment:.leading,spacing:4) {
            Text(card.title).font(.system(size:14,weight:.semibold))
            Text(card.subtitle).font(.system(size:12)).foregroundStyle(.secondary)
          }.lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
          if !condensed, let length = card.track?.song.duration, length > 0 {
            Text(String(format:"%d:%02d",Int(length)/60,Int(length)%60)).monospacedDigit().foregroundStyle(.secondary)
          }
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).help((browse==nil ? "Play ":"Select ") + card.title)
      if browse != nil || doublePlay {
        Button("Play "+card.title,systemImage:"play.fill"){
          if let track=card.track,!context.isEmpty {p.browser.play(context,at:track,player:p)}
          else {p.browser.open(card,player:p)}
        }.labelStyle(.iconOnly).buttonStyle(.plain)
      }
      if let track = card.track {
        Menu { AddActions(p:p,track:track) } label: {
          Image(systemName:"ellipsis").frame(width:22,height:26)
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().opacity(hover ? 1:0.65).help("Song options")
      }
    }.padding(6).background(.white.opacity(hover || (doublePlay && p.highlightedSong==card.id) ? 0.13 : 0),in:.rect(cornerRadius:12))
      .contentShape(Rectangle()).onHover { hover = $0 }
      .animation(.easeOut(duration:0.16),value:hover)
      .contextMenu { if let t = card.track { AddActions(p:p,track:t) } }
  }
}

struct CoverCard:View {
  let p:Player
  let card:MusicCard
  var size:CGFloat = 152
  @State private var hover = false
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body:some View {
    Button { p.browser.open(card,player:p) } label: {
      VStack(alignment:card.kind == .artist ? .center : .leading,spacing:4) {
        CoverThumb(path:card.image,size:size,round:card.kind == .artist)
          .shadow(color:.black.opacity(0.18),radius:6,y:4)
          .scaleEffect(hover && !reduced ? 1.025 : 1).padding(.bottom,7)
        Text(card.title).font(.system(size:14,weight:.semibold))
        Text(card.subtitle).font(.system(size:12)).foregroundStyle(.secondary)
      }.lineLimit(1).frame(width:size,alignment:.leading).contentShape(Rectangle())
    }.buttonStyle(.plain)
      .overlay(alignment:.topTrailing) {
        let loading = p.browser.playLoading == card.id
        if hover || loading {
          Button { p.browser.playCard(card,player:p) } label: {
            Group {
              if loading { ProgressView().controlSize(.small) }
              else { Image(systemName:"play.fill").font(.system(size:16,weight:.bold)) }
            }.frame(width:39,height:39).background(.black.opacity(0.5),in:.circle).glassEffect(.regular,in:.circle)
          }.buttonStyle(.plain).help("Play " + card.title).accessibilityLabel("Play " + card.title)
            .padding(.top,size-49).padding(.trailing,card.kind == .artist ? 22 : 10).transition(.opacity)
        }
      }
      .onHover { hover = $0 }.animation(reduced ? nil:.easeOut(duration:0.18),value:hover)
      .contextMenu {
        Button("Play",systemImage:"play.fill") { p.browser.playCard(card,player:p) }
        if let t = card.track { AddActions(p:p,track:t) } else {PinAction(player:p,card:card)}
      }
  }
}

// Taper the far edge while keeping cover art and hit targets in the same plane.
private struct SleeveOutline: Shape {
  var tilt:CGFloat
  var animatableData:CGFloat {
    get { tilt }
    set { tilt=newValue }
  }
  func path(in r:CGRect)->Path {
    let left=max(0,tilt)*r.height*0.105
    let right=max(0,-tilt)*r.height*0.105
    var result=Path()
    result.move(to:CGPoint(x:r.minX,y:r.minY+left))
    result.addLine(to:CGPoint(x:r.maxX,y:r.minY+right))
    result.addLine(to:CGPoint(x:r.maxX,y:r.maxY-right))
    result.addLine(to:CGPoint(x:r.minX,y:r.maxY-left))
    result.closeSubpath()
    return result
  }
}

// The selection belongs to the Home session. Moving between covers never starts audio.
struct AlbumFlow:View {
  let p:Player
  let cards:[MusicCard]
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.accessibilityReduceTransparency) private var solid
  @AppStorage("motion") private var motion=true
  @FocusState private var focused:Bool
  private var flat:Bool { reduced || !motion || ProcessInfo.processInfo.economise }
  private var center:Int {cards.firstIndex{$0.id==p.browser.homeAlbumID} ?? 0}

  static func slots(count:Int,center:Int,radius:Int=4)->[Int] {
    guard count>0 else{return []}
    let left=min(radius,(count-1)/2)
    let right=min(radius,count-1-left)
    return (-left...right).map{(center+$0+count)%count}
  }

  private func advance(_ delta:Int) {
    guard cards.count>1 else{return}
    let next=(center+delta%cards.count+cards.count)%cards.count
    withAnimation(flat ? nil:.spring(duration:0.25,bounce:0)) {
      p.browser.homeAlbumID=cards[next].id
    }
  }

  static func radius(_ span:CGFloat)->Int {
    min(9,max(4,1+Int(ceil((span/2-193)/96))))
  }

  private func sleeve(_ album:MusicCard,_ offset:Int,_ span:CGFloat)->some View {
    let depth=abs(offset)
    let sign:CGFloat=offset<0 ? -1:1
    let pairs=max(2,min(Self.radius(span),(cards.count-1)/2))
    let spacing=max(45,min(115,(span/2-193)/CGFloat(pairs-1)))
    let x:CGFloat=depth==0 ? 0:sign*(145+CGFloat(depth-1)*spacing)
    let outline=SleeveOutline(tilt:flat || depth==0 ? 0:sign)
    return Button {
      if offset==0 {p.browser.open(album,player:p)}
      else {focused=true;advance(offset)}
    } label:{
      CoverThumb(path:album.image,size:154)
        .overlay {RoundedRectangle(cornerRadius:13).fill(.black.opacity(0.12*Double(depth))).allowsHitTesting(false)}
        .overlay {
          RoundedRectangle(cornerRadius:13).strokeBorder(.white.opacity(depth==0 ? 0.32:0.16))
        }
        .clipShape(outline)
        .background(alignment:.top) {
          if !solid && !flat && depth==0 {
            CoverThumb(path:album.image,size:154)
              .scaleEffect(x:1,y:-1)
              .mask(LinearGradient(stops:[.init(color:.white.opacity(0.23),location:0),
                                         .init(color:.clear,location:0.23)],startPoint:.top,endPoint:.bottom))
              .offset(y:157).allowsHitTesting(false).accessibilityHidden(true)
          }
        }
        .overlay {
          if depth>0 && !flat {outline.stroke(.white.opacity(0.26),lineWidth:1)}
        }
    }.buttonStyle(.plain)
      .accessibilityLabel(album.title+", "+album.subtitle)
      .accessibilityHint(depth==0 ? "Open album":"Centre album")
      .accessibilityAddTraits(depth==0 ? .isSelected:[])
      .contextMenu {
        Button("Play",systemImage:"play.fill"){p.browser.playCard(album,player:p)}
        PinAction(player:p,card:album)
      }
      .scaleEffect(x:depth==0 ? 1:flat ? 0.76:0.62,y:depth==0 ? 1:flat ? 0.76:0.91)
      .offset(x:flat ? CGFloat(offset)*min(136,max(104,(span-120)/CGFloat(2*pairs))):x)
      .zIndex(-Double(depth))
      .transition(.opacity)
  }
  var body:some View {
    if !cards.isEmpty {
      let selected=cards[center]
      VStack(spacing:0) {
        GeometryReader { proxy in
          let radius=Self.radius(proxy.size.width)
          let visible=Self.slots(count:cards.count,center:center,radius:radius)
          let middle=min(radius,(cards.count-1)/2)
          ZStack {
            ForEach(Array(visible.enumerated()),id:\.element) { slot,i in
              sleeve(cards[i],slot-middle,proxy.size.width)
                .id(cards[i].id)
            }
          }.frame(width:proxy.size.width,height:160)
            .frame(height:192,alignment:.top).clipped()
            .contentShape(Rectangle())
            .simultaneousGesture(DragGesture(minimumDistance:16).onEnded { value in
              let dx=value.translation.width
              guard abs(dx)>abs(value.translation.height),abs(dx)>24 else{return}
              focused=true
              let steps=min(4,max(1,Int((abs(dx)/95).rounded())))
              advance(dx<0 ? steps:-steps)
            })
            .background(CoverWheel {advance($0)})
        }.frame(height:192)
        HStack(spacing:14) {
          Button("Previous album",systemImage:"chevron.left"){focused=true;advance(-1)}.disabled(cards.count==1)
          Button {p.browser.open(selected,player:p)} label:{
            VStack(spacing:2) {
              Text(selected.title).font(.headline)
              Text(selected.subtitle).font(.subheadline).foregroundStyle(.secondary)
            }.lineLimit(1).frame(maxWidth:320)
          }.buttonStyle(.plain).help("Open "+selected.title)
          Button("Play album",systemImage:"play.fill"){p.browser.playCard(selected,player:p)}
            .help("Play "+selected.title)
          Button("Next album",systemImage:"chevron.right"){focused=true;advance(1)}.disabled(cards.count==1)
        }.buttonStyle(.glass).labelStyle(.iconOnly).padding(.horizontal,12)
      }.focusable().focused($focused).onKeyPress(.rightArrow){advance(1);return .handled}
        .onKeyPress(.leftArrow){advance(-1);return .handled}
        .onKeyPress(.return){p.browser.open(selected,player:p);return .handled}
        .accessibilityAdjustableAction{advance($0 == .increment ? 1:-1)}
    }
  }
}

struct Rail:View {
  let p:Player
  let shelf:Shelf
  var canHide=false
  var loadingAlbums=false
  var rows:Bool { shelf.title == "Quick Picks" || shelf.title == "Trending Now" }
  var body:some View {
    VStack(alignment:.leading,spacing:10) {
      HStack {
        Text(shelf.title).font(.system(size:23,weight:.bold,design:.rounded))
        Spacer()
        if canHide {
          Button("Hide section",systemImage:"eye.slash"){p.hideDiscovery("Home · "+shelf.title)}
            .labelStyle(.iconOnly).buttonStyle(.plain).help("Hide section")
        }
        if shelf.cards.count > 5 {
          Button { p.browser.push(.all(shelf)) } label: {
            HStack(spacing:5) { Text("See All"); Image(systemName:"chevron.right").font(.caption.bold()) }
              .font(.callout.weight(.semibold)).padding(.horizontal,10).padding(.vertical,5)
              .background(.white.opacity(0.09),in:.capsule)
          }.buttonStyle(.plain).disabled(loadingAlbums)
        }
      }
      .frame(height:shelf.title=="Made for You" ? 30:nil)
      if shelf.title=="Made for You" && shelf.cards.isEmpty {
        HStack(spacing:19) {
          ForEach(0..<12,id:\.self) { _ in
            VStack(alignment:.leading,spacing:9) {
              RoundedRectangle(cornerRadius:13).frame(width:152,height:152)
              Capsule().frame(width:115,height:10)
              Capsule().frame(width:77,height:8)
            }
          }
        }.foregroundStyle(.white.opacity(0.09)).fixedSize()
          .frame(minWidth:0,maxWidth:.infinity,minHeight:211,maxHeight:211,alignment:.leading)
          .clipped().accessibilityElement(children:.ignore).accessibilityLabel("Loading recommendations")
      } else if canHide && shelf.title=="Recommended Albums" {
        AlbumFlow(p:p,cards:shelf.cards)
      } else {
        ScrollView(.horizontal) {
          if rows {
            LazyHGrid(rows:Array(repeating:GridItem(.fixed(58)),count:min(3,shelf.cards.count)),spacing:16) {
              ForEach(shelf.cards) { card in
                SongCell(p:p,card:card,condensed:true).frame(width:302)
              }
            }.padding(.vertical,2).scrollTargetLayout()
          } else {
            LazyHStack(alignment:.top,spacing:19) {
              ForEach(shelf.cards) { card in CoverCard(p:p,card:card) }
            }.padding(.vertical,5).scrollTargetLayout()
          }
        }.scrollIndicators(.never).scrollTargetBehavior(.viewAligned)
          .frame(height:shelf.title=="Made for You" ? 211:nil)
      }
    }.padding(.horizontal,4)
  }
}
// Only this overlay observes the changing offset. Scrolling shouldn't rebuild every shelf.
@Observable private final class ShelfPosition {
  var metrics = CGRect.zero
}
private struct ShelfScroller: View {
  let position: ShelfPosition
  let jump: (CGFloat)->Void
  @State private var hover = false
  @State private var grip: CGFloat?
  var body: some View {
    GeometryReader { proxy in
      let metrics = position.metrics
      let height = proxy.size.height
      let range = metrics.height - metrics.width
      if range > 1 && height > 32 {
        let thumb = min(height,max(32,height * metrics.width / metrics.height))
        let travel = max(1,height-thumb)
        let y = min(travel,max(0,metrics.minY/range*travel))
        ZStack(alignment:.top) {
          Capsule().fill(.primary.opacity(0.08)).frame(width:4)
          Capsule().fill(.primary.opacity(hover || grip != nil ? 0.8 : 0.38))
            .frame(width:hover || grip != nil ? 8 : 5,height:thumb).offset(y:y)
        }.frame(width:16,height:height,alignment:.top).contentShape(Rectangle())
          .onHover { hover = $0 }
          .gesture(DragGesture(minimumDistance:0).onChanged { event in
            let start = event.startLocation.y
            let offset = grip ?? ((y...y+thumb).contains(start) ? start-y : thumb/2)
            grip = offset
            jump(min(1,max(0,(event.location.y-offset)/travel))*range)
          }.onEnded { _ in grip=nil })
          .accessibilityElement().accessibilityLabel("Page position")
          .accessibilityValue("\(Int(y/travel*100)) percent")
          .accessibilityAdjustableAction { direction in
            jump(min(range,max(0,metrics.minY + (direction == .increment ? 1 : -1)*metrics.width*0.8)))
          }
      }
    }.frame(width:16).padding(.vertical,6)
  }
}

struct DiscoveryView:View {
  @State private var scrollMetrics = ShelfPosition()
  let p:Player
  var exploring:Bool
  private var d:Discovery { p.browser }
  @State private var pinned=[Shelf]()
  @State private var atTop=true
  @State private var hovering=false
  @State private var scrolling=false
  private let genres = ["R&B","Hip-Hop","Pop","Indie","Alternative","Jazz","Electronic","Rock","K-Pop"]
  private let moods = ["Chill","Late Night","Focus","Study","Workout","Driving","Romance","Sleep","Party"]
  func categories(_ title:String,_ choices:[String]) -> some View {
    VStack(alignment:.leading,spacing:10) {
      Text(title).font(.title2.bold())
      ScrollView(.horizontal) {
        HStack(spacing:9) {
          ForEach(choices,id:\.self) { name in
            Button { d.push(.category(name)) } label: {
              Text(name).font(.system(size:13,weight:.semibold)).padding(.horizontal,12).padding(.vertical,5)
            }.buttonStyle(.glass)
          }
        }.padding(.vertical,3)
      }.scrollIndicators(.never)
    }.padding(.horizontal,4)
  }
  var body:some View {
    let fresh = exploring ? d.exploreSections : d.homeSections(p.recent,hasLikedSeed:p.recent.isEmpty && p.likes.items.contains{$0.source=="YouTube Music" && $0.uri != nil})
    let shelves = d.visible(pinned.isEmpty ? fresh:pinned,home:!exploring)
    let locked = !atTop || hovering || scrolling || d.now || !d.path.isEmpty
    let revision = fresh.map { [$0.title]+$0.cards.map(\.id) }
    ScrollView {
      LazyVStack(alignment:.leading,spacing:25) {
        if !exploring {
          let hidden=d.hidden.filter{$0.hasPrefix("Home · ")}.sorted()
          if !hidden.isEmpty {
            Menu("Restore Home sections"){ForEach(hidden,id:\.self){ key in
              Button(String(key.dropFirst(7))){d.hidden.remove(key)}
            }}.fixedSize()
          }
        }
        if exploring {
          categories("Genres",genres)
          categories("Moods & Activities",moods)
        }
        ForEach(shelves) { section in Rail(p:p,shelf:section,canHide:!exploring) }
        if d.loading || (exploring && d.chartLoading) {
          ProgressView("Loading music…").frame(maxWidth:.infinity).padding(.vertical,36)
        } else if fresh.isEmpty || (exploring && (d.malaysia.isEmpty || d.global.isEmpty)) || d.home.isEmpty || d.explore.isEmpty {
          VStack(spacing:12) {
            Text("Some music couldn’t load. Check your connection.")
            Button("Try again") { Task { await d.discover(); if exploring { await d.charts() } } }.buttonStyle(.glass)
          }.frame(maxWidth:.infinity).padding(30)
        }
      }.padding(.top,12).padding(.bottom,32).padding(.trailing,16)
    }.scrollPosition(Binding(get:{exploring ? d.exploreScroll:d.homeScroll},set:{value in
      if exploring {d.exploreScroll=value} else {d.homeScroll=value}
    })).scrollIndicators(.never).frame(maxWidth:.infinity,maxHeight:.infinity)
      .onScrollGeometryChange(for:CGRect.self) { g in
        CGRect(x:0,y:g.contentOffset.y.rounded(),width:g.containerSize.height,height:g.contentSize.height)
      } action:{ _,value in
        scrollMetrics.metrics=value
        if atTop != (value.minY <= 1) { atTop=value.minY <= 1 }
      }
      .overlay(alignment:.trailing) {
        ShelfScroller(position:scrollMetrics) { y in
          if exploring { d.exploreScroll.scrollTo(y:y) } else { d.homeScroll.scrollTo(y:y) }
        }
      }
      .onScrollPhaseChange { _,phase in scrolling=phase != .idle }
      .onHover { hovering=$0 }
      .onChange(of:revision,initial:true) {
        if !locked || pinned.isEmpty { pinned=fresh }
        else {
          if let i=pinned.firstIndex(where:{$0.title=="Made for You" && $0.cards.isEmpty}) {
            if let mix=fresh.first(where:{$0.title=="Made for You"}) {pinned[i]=mix}
            else {pinned.remove(at:i)}
          }
          let existing=Set(pinned.map(\.id))
          pinned.append(contentsOf:fresh.filter { !existing.contains($0.id) })
        }
      }
      .onChange(of:locked) { if !locked { pinned=fresh } }
  }
}

private struct ArtistOverview:View {
  let p:Player
  let page:Page
  var body:some View {
    ScrollView {
      LazyVStack(alignment:.leading,spacing:18) {
        if let songs=page.sections.first(where:{$0.cards.first?.kind == .song}) {
          VStack(alignment:.leading,spacing:4) {
            HStack {
              Text("Top Songs").font(.system(size:23,weight:.bold,design:.rounded))
              Spacer()
              if songs.cards.count > 5 {
                Button("See All") { p.browser.push(.all(songs)) }.buttonStyle(.glass)
              }
            }
            let tracks=songs.cards.songs
            ForEach(songs.cards.prefix(5)) { card in
              SongCell(p:p,card:card,context:tracks)
            }
          }
        }
        ForEach([Kind.album,.playlist,.artist],id:\.self) { kind in
          if let section=page.sections.first(where:{$0.cards.first?.kind == kind}) {
            Rail(p:p,shelf:section,loadingAlbums:kind == .album && page.fetching)
          }
        }
      }.padding(.vertical,6)
    }
  }
}

struct DetailView:View {
  let p:Player
  let page:Page
  @AppStorage("browseCovers143") private var covers=false
  var selection:Kind? {page.selectedKind}
  @State private var retry = 0
  var artistPage:Bool { if case .collection(let card)=page.detail { return card.kind == .artist }; return false }
  var collection:Bool { if case .collection = page.detail { return true }; return false }
  var body:some View {
    VStack(alignment:.leading,spacing:14) {
      HStack(spacing:13) {
        Button("Back",systemImage:"chevron.left") { p.browser.back() }.labelStyle(.iconOnly).buttonStyle(.glass)
        if case .collection(let card) = page.detail, let photo=card.image ?? page.portrait {
          CoverThumb(path:photo,size:82,round:card.kind == .artist)
        }
        if covers, page.isSearch, (selection ?? page.sections.first?.cards.first?.kind) == .song, let artist=page.artist {
          Button { p.browser.open(artist,player:p) } label:{
            HStack(spacing:12) {
              CoverThumb(path:artist.image,size:64,round:true)
              VStack(alignment:.leading,spacing:3) {
                if !page.artistFirst {
                  Text(page.detail.title).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(artist.title).font(.system(size:26,weight:.bold)).minimumScaleFactor(0.75)
                Label("View Artist",systemImage:"arrow.up.right").font(.caption).foregroundStyle(.secondary)
              }.lineLimit(1)
            }.contentShape(Rectangle())
          }.buttonStyle(.plain).help("View Artist · "+artist.title)
        } else {
          Text(page.detail.title).font(.system(size:32,weight:.bold)).lineLimit(2).minimumScaleFactor(0.75).help(page.detail.title)
        }
        Spacer()
        if case .collection(let card)=page.detail {
          Menu {
            PinAction(player:p,card:card)
            if let songs=page.sections.first?.cards.songs,!songs.isEmpty {
              Button("Save Songs to Playlist…"){p.addSelection=songs.compactMap(SavedRecording.init)}
            }
          } label:{Image(systemName:"ellipsis").frame(minHeight:28)}.buttonStyle(.glass).menuIndicator(.hidden).fixedSize().help("Collection options")
        }
        if !artistPage, (selection ?? page.sections.first?.cards.first?.kind) == .song {
          if covers, page.isSearch, let songs=page.sections.first(where:{$0.cards.first?.kind == .song})?.cards,
             let song=songs.first(where:{$0.id == page.selectedSong}) ?? songs.first {
            Button { p.browser.open(song,player:p) } label:{
              Label("Play",systemImage:"play.fill").frame(minWidth:88,minHeight:36)
            }.buttonStyle(.glassProminent).fixedSize().help("Play "+song.title)
              .accessibilityLabel("Play "+song.title)
          }
          BrowseModeButton()
        }
        if page.fetching { ProgressView().controlSize(.small) }
        if collection, let songs = page.sections.first?.cards.songs, let first = songs.first {
          Button("Play",systemImage:"play.fill") { p.browser.play(songs,at:first,player:p) }.buttonStyle(.glassProminent)
          Button("Queue",systemImage:"text.append") { for t in songs { p.enqueue(t) } }.buttonStyle(.glass)
        }
      }.font(.system(size:16,weight:.semibold)).controlSize(.large)
      if !artistPage, page.sections.count > 1 {
        ScrollView(.horizontal) {
          HStack {
            ForEach(page.sections) { group in
              if let type = group.cards.first?.kind {
                Button(group.title) { page.selectedKind = type }.buttonStyle(.plain).fontWeight(.semibold)
                  .padding(.horizontal,14).padding(.vertical,7)
                  .background(.white.opacity((selection ?? page.sections.first?.cards.first?.kind) == type ? 0.21 : 0.06),in:.capsule)
              }
            }
          }
        }.scrollIndicators(.never)
      }
      if artistPage && !page.sections.isEmpty {
        ArtistOverview(p:p,page:page)
      } else if let group = page.sections.first(where:{ $0.cards.first?.kind == selection }) ?? page.sections.first {
        if group.cards.first?.kind == .song {
          SongResults(p:p,page:page,cards:group.cards)
        } else {
          ScrollView {
            LazyVGrid(columns:[GridItem(.adaptive(minimum:152),spacing:18)],spacing:20) {
              ForEach(group.cards) { card in CoverCard(p:p,card:card) }
            }.padding(.vertical,6)
          }
        }
      } else if !page.fetching {
        ContentUnavailableView(page.problem ? "Couldn’t load music" : "No results",systemImage:page.problem ? "wifi.slash":"music.note")
      }
      if page.problem {
        Button("Retry missing results") { retry += 1 }.buttonStyle(.glass)
      }
      Spacer(minLength:0)
    }.padding(.top,9).task(id:retry) {
      guard !page.loaded || retry>0 else{return}
      if case .search(let q)=page.detail {
        page.local=p.likes.items.filter{ $0.file != nil && ($0.song.title.localizedCaseInsensitiveContains(q) || $0.song.artist.localizedCaseInsensitiveContains(q)) }.map(MusicCard.recording)
      }
      await page.load()
    }
  }
}

struct Suggestions:View {
  let p:Player
  var d:Discovery { p.browser }
  var body:some View {
    VStack(alignment:.leading,spacing:6) {
      if d.term.isEmpty {
        HStack {
          Text(d.searches.isEmpty ? "Search songs, artists, albums and playlists" : "Recent Searches").font(.headline)
          Spacer()
          if !d.searches.isEmpty { Button("Clear All") { d.searches = [] } }
        }.padding(6)
        ScrollView {
          VStack {
            ForEach(d.searches,id:\.self) { q in
              HStack {
                Button { d.query = q; d.submit() } label: {
                  Label(q,systemImage:"clock").lineLimit(1).frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                }
                Button("Remove "+q,systemImage:"xmark") { d.searches.removeAll { $0 == q } }.labelStyle(.iconOnly)
              }.padding(6)
            }
          }
        }.frame(height:CGFloat(min(6,d.searches.count))*36)
      } else {
        Button { d.submit() } label: {
          HStack {
            Label("Search for “\(d.term)”",systemImage:"magnifyingglass").font(.headline).lineLimit(1)
            Spacer()
            if d.suggesting { ProgressView().controlSize(.small) } else { Image(systemName:"return") }
          }.contentShape(Rectangle()).padding(6)
        }
        if d.suggestionFailed { Text("Couldn’t load suggestions. Press Return to retry.").font(.callout) }
        let artists=d.suggestedArtists
        if !artists.isEmpty {
          ScrollView(.horizontal) {
            HStack(spacing:10) {
              ForEach(artists) { artist in
                Button {
                  d.record(d.term)
                  d.open(artist,player:p)
                } label:{
                  HStack(spacing:8) {
                    if let path=artist.image {CoverThumb(path:path,size:32,round:true)} else {Image(systemName:"person.crop.circle.fill").font(.title2)}
                    VStack(alignment:.leading,spacing:1) {
                      Text(artist.title).font(.headline)
                      Text("View Artist").font(.caption).foregroundStyle(.secondary)
                    }.lineLimit(1).frame(maxWidth:238,alignment:.leading)
                    Image(systemName:"arrow.up.right").font(.caption)
                  }.padding(7).background(.white.opacity(0.1),in:.rect(cornerRadius:12))
                }
              }
            }
          }.scrollIndicators(.never).frame(height:50)
        }
        ForEach((d.visible([Shelf("Suggestions",d.suggestions)],home:false).first?.cards ?? []).prefix(artists.isEmpty ? 5:4)) { card in
          Button {
            d.record(d.term)
            d.showingSuggestions = false
            d.open(card,player:p)
          } label: {
            HStack(spacing:10) {
              CoverThumb(path:card.image,size:37)
              VStack(alignment:.leading,spacing:2) {
                Text(card.title).bold()
                Text(card.subtitle).foregroundStyle(.secondary)
              }.lineLimit(1)
              Spacer()
              Image(systemName:"play.fill").font(.callout)
            }.contentShape(Rectangle()).padding(4)
          }
        }
      }
    }.buttonStyle(.plain).padding(12).frame(width:365).fixedSize(horizontal:false,vertical:true)
      .background(.black.opacity(0.65),in:.rect(cornerRadius:20))
      .scarrlettGlass(20).shadow(radius:20,y:10)
  }
}


struct QueuePanel:View {
  @Bindable var p:Player
  let close:()->Void
  let openFiles:()->Void
  @State private var target:String?
  func rows(_ list:[LikedTrack]) -> some View {
    ForEach(list,id:\.queueID) { item in
      HStack(spacing:8) {
        Image(systemName:"line.3.horizontal").foregroundStyle(.secondary)
          .frame(width:16,height:40).contentShape(Rectangle()).draggable(item.queueID).help("Drag to reorder")
        Button { p.playQueued(item) } label: {
          HStack(spacing:9) {
            CoverThumb(path:item.image,size:38)
            VStack(alignment:.leading,spacing:3) {
              Text(item.song.title).fontWeight(.medium)
              if p.smartIDs.contains(item.queueID){Label("Suggested",systemImage:"sparkles").font(.caption2).foregroundStyle(.tint)}
              Text(item.song.artist).font(.caption).foregroundStyle(.secondary)
            }.lineLimit(1).frame(maxWidth:.infinity,alignment:.leading)
          }.contentShape(Rectangle())
        }.help("Play now")
        Button("Remove",systemImage:"minus.circle") { p.removeQueued(item) }
          .labelStyle(.iconOnly).help("Remove from queue")
      }.buttonStyle(.plain).padding(.vertical,2).contentShape(Rectangle())
        .background(.white.opacity(target == item.queueID ? 0.16:0),in:.rect(cornerRadius:8))
        .dropDestination(for:String.self) { items,_ in
          guard let id = items.first, (p.upcoming+p.suggested).contains(where:{ $0.queueID == id }) else { return false }
          p.moveQueued(id,to:item)
          return true
        } isTargeted:{ over in target = over ? item.queueID:nil }
        .contextMenu {
          PlaylistAction(player:p,track:item)
          Button("Play Next") { p.enqueue(item,first:true) }
          Button("Remove") { p.removeQueued(item) }
        }
    }
  }
  var body:some View {
    VStack(alignment:.leading,spacing:12) {
      HStack {
        Text("Queue").font(.title2.bold())
        Spacer()
        if p.streaming,let current=p.current {
          Button("Save Queue as Playlist",systemImage:"text.badge.plus"){
            p.addSelection=([current]+p.upcoming).compactMap(SavedRecording.init)
          }.labelStyle(.iconOnly).help("Save Queue as Playlist")
        }
        if p.streaming && (!p.upcoming.isEmpty || !p.suggested.isEmpty) {
          Button("Clear",action:p.clearQueue).buttonStyle(.plain).foregroundStyle(.secondary)
        }
        Button("Close queue",systemImage:"xmark",action:close).labelStyle(.iconOnly).buttonStyle(.glass)
      }
      Text("Now Playing").font(.headline)
      HStack(spacing:10) {
        Sleeve(p:p).frame(width:46,height:46).clipShape(.rect(cornerRadius:8))
        VStack(alignment:.leading,spacing:3) {
          Text(p.info?.title ?? p.source).bold()
          Text(p.info?.artist ?? "").foregroundStyle(.secondary)
        }.lineLimit(1)
      }
      Divider()
      if p.streaming {
        Toggle("Autoplay",isOn:$p.autoplay).toggleStyle(.switch).controlSize(.small).font(.headline)
      }
      ScrollView {
        LazyVStack(alignment:.leading,spacing:9) {
          if p.streaming {
            Text("Up Next").font(.headline)
            if p.upcoming.isEmpty { Text("Choose Play Next or Add to Queue from a song’s menu.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true) }
            rows(p.upcoming)
            if p.autoplay {
              Divider()
              Text("Autoplay").font(.headline)
              if p.loop { Text("Paused while Repeat is on").foregroundStyle(.secondary) }
              else {
                rows(p.suggested)
                if !p.radioMessage.isEmpty { Text(p.radioMessage).foregroundStyle(.secondary) }
                if p.suggested.isEmpty && p.radioTask == nil {
                  if p.upcoming.count > 1 { Text("Similar music will follow your queue.").foregroundStyle(.secondary) }
                  else { Button("Find similar songs",action:p.fillRadio).buttonStyle(.glass) }
                }
              }
            }
            if !p.likes.items.isEmpty {
              Divider()
              Text("Liked Songs").font(.headline)
              ForEach(p.likes.items.filter { $0.source == "YouTube Music" && $0.uri != p.uri }) { item in
                Button { p.enqueue(item) } label: {
                  HStack {
                    SavedCover(p:p,item:item)
                    Text(item.song.title).lineLimit(1)
                    Spacer()
                    Image(systemName:p.upcoming.contains(where:{ $0.uri == item.uri }) ? "checkmark":"plus.circle")
                  }
                }.buttonStyle(.plain).help("Add to queue")
              }
            }
          } else if p.source == "Local" {
            HStack {
              Text("Up Next").font(.headline)
              Spacer()
              Button("Clear") { p.tracks = Array(p.tracks.prefix(p.index+1)) }
            }
            ForEach(p.tracks.indices.filter { $0 > p.index },id:\.self) { i in
              HStack {
                Image(systemName:"line.3.horizontal").draggable(String(i))
                Button(p.tracks[i].deletingPathExtension().lastPathComponent) { p.load(i) }.lineLimit(2)
                Spacer()
                Button("Move up",systemImage:"arrow.up") { p.moveLocal(i,-1) }.labelStyle(.iconOnly).disabled(i == p.index+1)
                Button("Remove",systemImage:"minus.circle") { p.tracks.remove(at:i) }.labelStyle(.iconOnly)
              }.buttonStyle(.plain).dropDestination(for:String.self) { data,_ in
                guard let value = data.first, let from = Int(value), from > p.index,p.tracks.indices.contains(from) else { return false }
                p.tracks.insert(p.tracks.remove(at:from),at:i)
                return true
              }
            }
            Button("Open playlist…",action:openFiles).buttonStyle(.glass)
          } else { Text("Preview has one track.") }
        }.frame(maxWidth:.infinity,alignment:.leading)
      }
    }.padding(17).frame(width:280).frame(maxHeight:.infinity,alignment:.top)
      .background(.black.opacity(0.20),in:.rect(cornerRadius:24))
      .scarrlettGlass(24)
      .overlay { RoundedRectangle(cornerRadius:24).strokeBorder(.white.opacity(0.14)).allowsHitTesting(false) }
      .shadow(color:.black.opacity(0.13),radius:14,y:7)
  }
}

struct BrowseModeButton:View {
  @AppStorage("browseCovers143") var covers=false
  var body:some View {
    Button(covers ? "List":"Covers",systemImage:covers ? "list.bullet":"rectangle.stack") { covers.toggle() }
      .buttonStyle(.glass).help(covers ? "Return to list":"Browse covers without changing playback")
  }
}

// Observe just this strip. Vertical trackpad gestures still scroll the page.
private struct CoverWheel:NSViewRepresentable {
  let move:(Int)->Void
  final class Target:NSView {
    var action:((Int)->Void)?
    var monitor:Any?
    var travel:CGFloat=0
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      if let monitor {NSEvent.removeMonitor(monitor);self.monitor=nil}
      guard window != nil else{return}
      monitor=NSEvent.addLocalMonitorForEvents(matching:.scrollWheel) { [weak self] event in
        guard let self,let window=self.window,event.window===window,window.isKeyWindow,
          self.visibleRect.contains(self.convert(event.locationInWindow,from:nil)) else{return event}
        let dx=event.scrollingDeltaX,dy=event.scrollingDeltaY
        if event.hasPreciseScrollingDeltas {
          if event.phase == .began {self.travel=0}
          guard abs(dx)>abs(dy) else{return event}
          self.travel+=dx
          if abs(self.travel)>=54 {
            let steps=Int(self.travel/54)
            self.travel-=CGFloat(steps)*54
            self.action?(-max(-4,min(4,steps)))
          }
        } else {
          guard abs(dx)>abs(dy) || event.modifierFlags.contains(.shift) else { return event }
          let delta=abs(dx)>abs(dy) ? dx:dy
          if delta != 0 {self.action?(delta<0 ? 1:-1)}
        }
        return nil
      }
    }
  }
  func makeNSView(context:Context)->Target {Target()}
  func updateNSView(_ view:Target,context:Context){view.action=move}
  static func dismantleNSView(_ view:Target,coordinator:()) {
    if let monitor=view.monitor {NSEvent.removeMonitor(monitor);view.monitor=nil}
    view.action=nil
  }
}

struct SleeveBrowser:View {
  let p:Player
  let cards:[MusicCard]
  @Binding var selection:String?
  var headerPlay=false
  var compact=false
  let play:(MusicCard)->Void
  @Environment(\.accessibilityReduceMotion) var reduced
  @FocusState var focused:Bool
  var index:Int {selection.flatMap {id in cards.firstIndex{$0.id==id}} ?? 0}
  func move(_ by:Int) {
    guard !cards.isEmpty else{return}
    let current=index
    let next=min(cards.count-1,max(0,current+by))
    guard selection != cards[next].id else{return}
    selection=cards[next].id
  }
  private func tile(_ position:Int,_ i:Int,_ step:CGFloat)->some View {
    let distance=position-i
    let item=cards[position]
    return Button {
      focused=true
      move(distance)
    } label:{
      Group {
        if let track=item.track, track.file != nil || track.source=="Preview" {
          SavedCover(p:p,item:track).scaleEffect(104.0/48).frame(width:104,height:104)
        } else {CoverThumb(path:item.image,size:104)}
      }.overlay(alignment:.bottomTrailing) {
          if let uri=p.uri,uri==item.id {
            SwiftUI.Image(systemName:"waveform").padding(6).background(.black.opacity(0.7),in:.circle)
          }
        }
    }.buttonStyle(.plain).accessibilityLabel(item.title+", "+item.subtitle)
      .accessibilityAddTraits(position==i ? .isSelected:[])
      .scaleEffect(compact ? 0.54:1)
      .scaleEffect(reduced || distance==0 ? 1:0.82)
      .rotation3DEffect(.degrees(reduced || distance==0 ? 0:(distance < 0 ? 28.0 : -28.0)),axis:(x:0,y:1,z:0))
      .opacity(distance==0 ? 1:max(0.3,1-0.18*Double(abs(distance))))
      .offset(x:CGFloat(distance)*step)
      .zIndex(-Double(abs(distance)))
  }
  var body:some View {
    if !cards.isEmpty {
      let i=index
      let card=cards[i]
      VStack(spacing:5) {
        HStack(spacing:10) {
          Button("Previous cover",systemImage:"chevron.left"){move(-1)}.disabled(i==0)
          GeometryReader { proxy in
            let step:CGFloat = compact ? 70 : min(118,max(82,proxy.size.width/5))
            ZStack {
              let radius=min(8,Int(ceil(proxy.size.width/(2*step)))+1)
              ForEach(max(0,i-radius)..<min(cards.count,i+radius+1),id:\.self) { position in
                tile(position,i,step)
              }
            }.frame(width:proxy.size.width,height:compact ? 60:112).clipped()
              .animation(reduced ? nil:.interactiveSpring(response:0.17,dampingFraction:0.95),value:i)
              .background(CoverWheel { delta in move(delta) })
          }.frame(height:compact ? 60:112)
          Button("Next cover",systemImage:"chevron.right"){move(1)}.disabled(i==cards.count-1)
        }.labelStyle(.iconOnly).buttonStyle(.glass)
        HStack {
          Text("\(i+1) / \(cards.count)").monospacedDigit().foregroundStyle(.secondary)
          Text(card.title).fontWeight(.semibold)
          Text(card.subtitle).foregroundStyle(.secondary)
          if !headerPlay { Button("Play",systemImage:"play.fill"){play(card)}.buttonStyle(.glass) }
        }.lineLimit(1)
      }.padding(10).scarrlettGlass(20).focusable().focused($focused)
        .onAppear {if selection==nil {selection=cards.first?.id}}
        .onKeyPress(.leftArrow){move(-1);return .handled}
        .onKeyPress(.rightArrow){move(1);return .handled}
        .onKeyPress(.return){play(card);return .handled}
        .accessibilityAdjustableAction {move($0 == .increment ? 1:-1)}
    }
  }
}

private struct SearchLead:View {
  let p:Player
  let page:Page
  let song:MusicCard?
  @ViewBuilder var profile:some View {
    if let artist=page.artist {
      Button {p.browser.open(artist,player:p)} label:{
        HStack(spacing:12){
          CoverThumb(path:artist.image,size:68,round:true)
          VStack(alignment:.leading,spacing:4) {
            Text(artist.title).font(.title2.bold())
            Label("View Artist",systemImage:"arrow.up.right").font(.body).foregroundStyle(.secondary)
          }.lineLimit(1)
          Spacer(minLength:0)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
    }
  }
  @ViewBuilder var recording:some View {
    if let song { SongCell(p:p,card:song) }
  }
  var body:some View {
    VStack(alignment:.leading,spacing:6) {
      ViewThatFits(in:.horizontal) {
        HStack(spacing:16){
          if page.artistFirst {profile.frame(minWidth:225);Divider().frame(height:44)}
          recording.frame(minWidth:375)
          if page.artist != nil && !page.artistFirst {Divider().frame(height:44);profile.frame(minWidth:225)}
        }
        VStack(alignment:.leading){profile;recording}
      }
      if let credits=song?.credits,credits.count>1 {
        ScrollView(.horizontal){
          HStack {ForEach(credits){ artist in
            Button(artist.title){p.browser.open(artist,player:p)}.buttonStyle(.glass)
          }}
        }.scrollIndicators(.never)
      }
    }.padding(12).scarrlettGlass(20)
  }
}

private struct SongResults:View {
  let p:Player
  @Bindable var page:Page
  let cards:[MusicCard]
  @AppStorage("browseCovers143") var covers=false
  @Environment(\.accessibilityReduceMotion) private var reduceListMotion
  @State private var limit=60
  @State private var compact=false
  var body:some View {
    let context=page.isSearch ? []:cards.songs
    ScrollViewReader { reader in
      ScrollView {
        LazyVStack(alignment:.leading,spacing:4) {
          if page.isSearch && !covers {
            SearchLead(p:p,page:page,song:cards.first)
            if cards.count>1 {Text("Other matches").font(.headline).padding(.top,8)}
          }
          ForEach(cards.prefix(limit).dropFirst(page.isSearch && !covers ? 1:0)) { card in
            SongCell(p:p,card:card,context:context,condensed:covers,browse:covers ? {page.selectedSong=card.id}:nil)
              .background(Color(rgb:p.accent).opacity(covers && card.id==(page.selectedSong ?? cards.first?.id) ? 0.16:0),in:.rect(cornerRadius:12))

              .id(card.id)
              .onAppear {if limit<cards.count, card.id==cards[limit-1].id {limit+=60}}
          }
          if !page.popular.isEmpty,let artist=page.artist {
            Text("More by "+artist.title).font(.headline).padding(.top,12)
            ForEach(page.popular){item in SongCell(p:p,card:item)}
          }
        }.scrollTargetLayout()
      }.scrollPosition(id:$page.topSong,anchor:.top)
      .safeAreaInset(edge:.top,spacing:6){
        if covers {
          SleeveBrowser(p:p,cards:cards,selection:$page.selectedSong,headerPlay:page.isSearch,compact:compact){card in
            if let track=card.track,!context.isEmpty {p.browser.play(context,at:track,player:p)}
            else {p.browser.open(card,player:p)}
          }
        }
      }
      .onAppear {
        if let i=cards.firstIndex(where:{$0.id==page.topSong}) {limit=max(limit,i+60)}
      }
      .task(id:covers ? page.selectedSong:nil) {
        // Superseded selections must never start a second scrolling animation.
        guard covers,let value=page.selectedSong else{return}
        do {try await Task.sleep(for:.milliseconds(130))} catch {return}
        guard !Task.isCancelled,let i=cards.firstIndex(where:{$0.id==value}) else{return}
        if i>=limit {limit=min(cards.count,(i/60+1)*60)}
        let previous=page.topSong.flatMap { id in cards.firstIndex { $0.id==id } }
        let nearby = abs(i-(previous ?? 0)) <= 6
        withAnimation(nearby && !reduceListMotion ? .easeOut(duration:0.19):nil) {
          reader.scrollTo(value,anchor:.top)
        }
      }
    }.onGeometryChange(for:Bool.self) { $0.size.height < 240 } action: { compact=$0 }
  }
}
