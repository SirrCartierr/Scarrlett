import SwiftUI

@main struct Scarrlett: App {
  @Environment(\.openWindow) private var openWindow
  @AppStorage("uiLanguage") private var language="system"
  private var locale:Locale {language=="system" ? .current:Locale(identifier:language)}
  @State private var accounts=Accounts()
  private var p:Player {accounts.player}
  @State private var updates=Updates.shared
  @State private var floatingPanel:NSPanel?
  @State private var handledSignInRequest=false
  var body: some Scene {
    Window("Scarrlett", id: "player") {
      Deck(p:p,accounts:accounts).modifier(ConnectionLifecycle(p:p))
        .safeAreaInset(edge: .top) {
          if accounts.needsUnlock && !accounts.showingSettings {
            HStack {
              Label("Guest mode", systemImage: "lock")
              Button("Unlock saved account…") { accounts.unlockAccount() }
            }.padding(6)
          }
        }
        .id(ObjectIdentifier(p)).defaultAppStorage(p.library.defaults).environment(\.locale,locale)
        .onOpenURL { url in
          guard SpaceInvite(url.absoluteString) != nil else{return}
          accounts.showingSettings=false
          p.soundspace.invitation=url.absoluteString
          p.browser.select(.soundspace)
          p.browser.path=[]
        }
        .onChange(of:ObjectIdentifier(p),initial:true){p.startClock()}
        .onChange(of:updates.panel) {
          if updates.panel {accounts.selectSettings(.general);openWindow(id:"player")}
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in
          floatingPanel?.close()
          floatingPanel=nil
          accounts.sync()
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willTerminateNotification)) { _ in p.flushListening();p.savePosition() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didResignActiveNotification)) { _ in
          p.flushListening();p.savePosition()
          guard p.playing,p.library.defaults.bool(forKey:"autoMini"),floatingPanel==nil,
                !NSApp.windows.contains(where:{$0.isVisible && $0.identifier?.rawValue=="mini"}) else{return}
          // A nonactivating panel avoids stealing focus from the destination app.
          let panel=NSPanel(contentRect:.zero,styleMask:[.nonactivatingPanel,.titled,.closable,.fullSizeContentView],backing:.buffered,defer:false)
          panel.isReleasedWhenClosed=false
          panel.hidesOnDeactivate=false
          panel.titlebarAppearsTransparent=true
          panel.isMovableByWindowBackground=true
          let host=NSHostingView(rootView:Mini(p:p,restore:{NSApp.activate(ignoringOtherApps:true);openWindow(id:"player")})
            .defaultAppStorage(p.library.defaults).environment(\.locale,locale))
          panel.contentView=host
          panel.setContentSize(host.fittingSize)
          panel.setFrameAutosaveName("ScarrlettAutoMini")
          if !panel.setFrameUsingName("ScarrlettAutoMini"){panel.center()}
          floatingPanel=panel
          panel.orderFrontRegardless()
        }
        .onAppear {
        updates.start(accounts)
        NSApp.setActivationPolicy(.regular)
        // Use the installed artwork even when macOS retains an older icon.
        if let url=Bundle.main.url(forResource:"AppIcon",withExtension:"icns"),
           let icon=NSImage(contentsOf:url) {
          NSApp.applicationIconImage=icon
          NSApp.dockTile.display()
        }
        NSApp.activate(ignoringOtherApps: true)
        if CommandLine.arguments.contains("--sign-in"),!handledSignInRequest {
          accounts.selectSettings(.account)
          handledSignInRequest=true
          Task { @MainActor in
            await Task.yield()
            if accounts.session==nil {accounts.signIn()}
          }
        }
      }
    }.windowStyle(.hiddenTitleBar).defaultSize(width: 1060, height: 686)
    .commands {
      CommandGroup(after:.appInfo) {
        Button("Check for Updates…"){updates.check(manual:true)}
        Button("Profile…"){accounts.selectSettings(.profile); openWindow(id:"player")}
      }
      CommandGroup(replacing:.appSettings) {
        Button("Settings…"){accounts.selectSettings(.general); openWindow(id:"player")}.keyboardShortcut(",")
      }
    }
    Window("Mini Player", id: "mini") {
      Mini(p:p).tint(Color(rgb:p.accent)).animation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil:.easeInOut(duration:0.5),value:p.accent).id(ObjectIdentifier(p)).defaultAppStorage(p.library.defaults).environment(\.locale,locale)
    }.windowStyle(.hiddenTitleBar).windowResizability(.contentSize)
  }
}

struct Mini: View {
  @AppStorage("allSpaces") private var allSpaces=false
  @AppStorage("nextLyric") private var nextLyric=false
  let p: Player
  var restore:(()->Void)?=nil
  @AppStorage("miniReading") var reading="Original"
  @AppStorage("miniWidth") var miniWidth=490.0
  @AppStorage("floating") var floating=true
  @AppStorage("look") var look = Look.original
  @Environment(\.openWindow) var openWindow
  var body: some View {
    HStack(spacing: 14) {
      Sleeve(p: p).frame(width: 62, height: 62).clipShape(.rect(cornerRadius: 12))
      VStack(alignment: .leading, spacing: 7) {
        Text(p.info?.title ?? p.source).font(.headline)
        if let i = p.active, p.sheet.lines.indices.contains(i) {
          Text(p.miniLine(i)).foregroundStyle(Color(rgb:p.accent)).id(reading)
          if nextLyric,p.sheet.lines.indices.contains(i+1) {
            Text(p.miniLine(i+1)).font(.caption).foregroundStyle(.secondary)
          }
        } else {
          Text(p.info?.artist ?? "Open Scarrlett").foregroundStyle(.secondary)
        }
      }.frame(maxWidth: .infinity, alignment: .leading).lineLimit(1)
        .help(p.active.flatMap{p.sheet.lines.indices.contains($0) ? p.miniLine($0):nil} ?? "")
      Transport(p: p, mini: true).disabled(p.info == nil)
      Button("Player", systemImage: "arrow.up.left.and.arrow.down.right") {
        if let restore {restore()} else {openWindow(id:"player")}
      }.labelStyle(.iconOnly).buttonStyle(.glass)
    }.padding(15).frame(width: max(460,min(720,miniWidth)), height: 98).scarrlettGlass(22).background(MiniLevel(floating:floating,allSpaces:allSpaces)).background(Aura(p: p, look: look,miniature:true)).foregroundStyle(
      .white
    ).environment(\.colorScheme, .dark).preferredColorScheme(.dark)
  }
}

private struct MiniLevel:NSViewRepresentable {
  var floating:Bool
  var allSpaces:Bool
  func makeNSView(context:Context)->NSView {NSView()}
  func updateNSView(_ view:NSView,context:Context){
    DispatchQueue.main.async {
      guard let window=view.window else{return}
      window.level=floating ? .floating:.normal
      if allSpaces {
        window.collectionBehavior.remove(.moveToActiveSpace)
        window.collectionBehavior.insert(.canJoinAllSpaces)
      } else {window.collectionBehavior.remove(.canJoinAllSpaces)}
    }
  }
}

private struct PlayBarBounds: PreferenceKey {
  static var defaultValue: Anchor<CGRect>? { nil }
  static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
    value = nextValue() ?? value
  }
}

struct Deck: View {
  let p: Player
  var accounts:Accounts?=nil
  private var updates:Updates {Updates.shared}
  private var d:Discovery { p.browser }
  @AppStorage("pinMain") private var pinMain=false
  @State private var watch: VideoOption?
  @State private var resumeSearch=false
  private var covered:Bool {accounts?.showingSettings == true}
  @State private var options = false
  @State private var editor:StyleEdit?
  @State private var showWait=false
  @State private var queue = false
  @State private var narrowQueue = false
  @State private var focus = false
  @FocusState private var typing:Bool
  @AppStorage("profile.photo") private var profileData=Data()
  @AppStorage("cinematicLyrics") private var cinematic = false
  private var immersive:Bool { cinematic && lyrics && d.now && !covered && p.info != nil }
  @AppStorage("lyricsVisible") private var lyrics = true
  @AppStorage("look") private var look = Look.original
  @Environment(\.openWindow) private var openWindow
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Namespace private var tabs
  @Namespace private var art
  var motion: Animation? { reduced ? nil : .smooth(duration:0.34) }
  var seed: LikedTrack? { p.recent.first ?? p.likes.items.first { $0.source == "YouTube Music" } }
  func select(_ source:String) {
    // A new source may create the bar and its destination together. There
    // is no existing small cover for matched geometry on that first frame.
    var transaction=Transaction(animation:nil)
    transaction.disablesAnimations=true
    withTransaction(transaction) {
      closeSearch()
      queue=false
      p.select(source)
      d.now = p.info != nil
    }
  }
  func showPlayer() {
    closeSearch()
    guard p.info != nil,!d.now else { return }
    withAnimation(motion) { d.select(.player) }
  }
  func closeSearch() { d.showingSuggestions = false; typing = false }
  func editLyrics() {
    closeSearch()
    options=false
    if editor==nil {p.editingStyle=true; editor=StyleEdit(p.styles) }
  }
  func closeEditor(save: Bool) {
    editor?.finish(save:save)
    editor=nil;p.editingStyle=false
    if !save {p.restoreLibrary()}
  }
  func back() {
    if let edit=editor {
      if !edit.cancelNaming() { closeEditor(save:false) }
      return
    }
    if covered { accounts?.closeSettings(); return }
    withAnimation(motion) {
      if typing || d.showingSuggestions { closeSearch() }
      else if focus { focus = false }
      else if queue { queue = false }
      else { d.back() }
    }
  }
  func openFiles() {
    p.openFiles()
    if p.source == "Local" && p.info != nil { showPlayer() }
  }

  var search:some View {
    @Bindable var browser = d
    return HStack(spacing:8) {
      Image(systemName:"magnifyingglass").font(.system(size:13,weight:.medium))
      TextField("Search music",text:$browser.query)
        .textFieldStyle(.plain).focused($typing).accessibilityLabel("Search music")
        .onSubmit { if !d.term.isEmpty { d.submit(); closeSearch() } }
        .simultaneousGesture(TapGesture().onEnded { d.showingSuggestions = true; d.suggest() })
        .onChange(of:d.query) { _,_ in
          if typing { d.showingSuggestions = true; d.suggest() }
        }
        .onExitCommand { closeSearch() }
      if !d.query.isEmpty {
        Button("Clear search",systemImage:"xmark.circle.fill") { d.query = ""; typing = true }
          .buttonStyle(.plain).labelStyle(.iconOnly)
      } else if !typing { Text("⌘K").font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
    }.padding(.horizontal,13).frame(height:36).crystal()
      .overlay { Capsule().strokeBorder(.white.opacity(typing ? 0.55:0),lineWidth:1.5).allowsHitTesting(false) }
      .animation(motion,value:typing)
      .contentShape(Capsule()).onTapGesture { typing = true; d.showingSuggestions = true }

      .overlay(alignment:.topLeading) {
        if d.showingSuggestions { Suggestions(p:p).offset(y:46).transition(.opacity) }
      }.zIndex(5)
  }

  func navigation(compact:Bool,showRoomName:Bool) -> some View {
    HStack(spacing:2) {
      ForEach(Destination.allCases,id:\.self) { dest in
        Button {
          closeSearch()
          withAnimation(motion) { d.select(dest) }
        } label: {
          HStack(spacing:6) {
            Image(systemName:dest.symbol)
              .foregroundStyle(dest == .library ? Color(rgb:p.accent) : dest == .player ? Color(rgb:p.accent) : .white)
            if !compact || (dest == .soundspace && showRoomName) { Text(LocalizedStringKey(dest.rawValue)) }
            if dest == .soundspace && p.soundspace.live { Circle().fill(.green).frame(width:6,height:6) }
          }.font(.system(size:13,weight:.semibold))
            .opacity(d.active == dest && (d.now || d.path.isEmpty) ? 1:0.75)
            .padding(.vertical,9).padding(.horizontal,compact ? 9:8).contentShape(Capsule())
            .background {
              if d.active == dest && (d.now || d.path.isEmpty) {
                Capsule().fill(.white.opacity(0.17)).matchedGeometryEffect(id:"tab",in:tabs)
              }
            }
        }.buttonStyle(.plain).accessibilityLabel(dest.rawValue).help(dest.rawValue)
          .accessibilityAddTraits(d.active == dest ? .isSelected : [])
          .disabled(dest == .player && p.info == nil)
      }
    }.fixedSize().padding(4).crystal()
  }
  var header:some View {
    GeometryReader { geo in
      let w = geo.size.width
      HStack(spacing:10) {
        Button {
          closeSearch()
          withAnimation(motion) { d.returnHome() }
        } label: {
          Text("Scarrlett").font(.custom("SnellRoundhand",fixedSize:36))
            .fixedSize().padding(.horizontal,4).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel("Scarrlett, go to Home").help("Go to Home")
        search.frame(minWidth:142,idealWidth:w * 0.24,maxWidth:310).padding(.leading,6).zIndex(2)
        Spacer(minLength:0)
        if !focus { navigation(compact:w < 1090,showRoomName:w >= 785) }
        Spacer(minLength:0)
        Button("Appearance and lyrics", systemImage: "slider.horizontal.3") { closeSearch(); options.toggle() }
          .popover(isPresented:$options) { Options(editLyrics:editLyrics,p:p) }.help("Appearance and lyrics")
          .buttonStyle(.glass).labelStyle(.iconOnly).controlSize(.large)
        Menu {
          if let accounts {
            Button("Profile & Settings…",systemImage:"person.crop.circle") {
              closeSearch()
              accounts.selectSettings(.profile)
            }
          }
          Button("Playlists",systemImage:"music.note.list") {
            closeSearch()
            withAnimation(motion) { d.showLibrary(.playlists) }
          }
          Button(updates.newer==nil ? "Updates…":"Update Available…",systemImage:"arrow.down.circle"){updates.panel=true}
          if let data=p.library.defaults.data(forKey:"lastQueue.120"),let point=try? JSONDecoder().decode(ResumePoint.self,from:data) {
            Button("Restore Last Queue",systemImage:"arrow.counterclockwise"){p.restorePosition(point)}
          }
          Divider()
          Button("Mini player",systemImage:"pip") { openWindow(id:"mini") }.keyboardShortcut("m",modifiers:[.command,.shift])
          Button("Open audio or playlist…",systemImage:"folder",action:openFiles).keyboardShortcut("o")
          if !p.tracks.isEmpty { Button("Export playlist…",systemImage:"square.and.arrow.up",action:p.save) }
          Divider()
          Button("Local files",systemImage:"folder") { if p.tracks.isEmpty { openFiles() } else { select("Local") } }
          Button("Preview",systemImage:"play.circle") { select("Preview") }
        } label:{
          ProfileAvatar(data:profileData,size:32)
            .overlay(Circle().strokeBorder(Color(rgb:p.accent),lineWidth:1.5))
            .frame(width:40,height:40).contentShape(Rectangle())
        }
          .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
          .help("Profile, settings and more")
          .accessibilityLabel("Profile menu")
          .accessibilityValue(updates.newer == nil ? "" : "Scarrlett update available")
          .overlay(alignment:.topTrailing){if updates.newer != nil {Circle().fill(Color(rgb:p.accent)).frame(width:7,height:7).allowsHitTesting(false)}}
      }.frame(width:w,height:44)
    }.frame(height:44).zIndex(3)
  }

  private enum Mood:Hashable { case artwork, split, cinematic }
  private var mood:Binding<Mood> {
    Binding(get:{ !lyrics ? .artwork : (cinematic ? .cinematic : .split) },set:{ choice in
      withAnimation(motion) {
        // Keep the preferred lyric layout when hiding lyrics from the player.
        if choice != .artwork { cinematic = choice == .cinematic }
        lyrics = choice != .artwork
      }
    })
  }

  var player:some View {
    ZStack(alignment:.topLeading) {
      GeometryReader { geo in
        let w = geo.size.width
        let h = geo.size.height - (focus ? 0 : 32)
        let side = max(100,min(w * (lyrics ? 0.36 : 0.55),h - 116))
        if immersive {
          let thumb = min(112, max(44,h * 0.17))
          VStack(alignment:.leading,spacing:6) {
            Karaoke(p:p,look:look)
              .frame(maxWidth:1040).frame(maxWidth:.infinity).clipped()
            if let song=p.info {
              HStack(alignment:.bottom,spacing:14) {
                Sleeve(p:p).frame(width:thumb,height:thumb).clipShape(.rect(cornerRadius:12))
                VStack(alignment:.leading,spacing:4) {
                  Text(song.title).font(.title2.bold())
                  HStack(spacing:5) {
                    PlaybackCredit(p:p,song:song)
                    if !song.album.isEmpty {
                      Text("•")
                      PlaybackCredit(p:p,song:song,album:true)
                    }
                  }.font(.body)
                }.lineLimit(1)
              }
            }
          }.padding(.top,42)
        } else {
        HStack(spacing:w * 0.072) {
          if w > 570 || !lyrics { Album(p:p,side:side,look:look,art:art) }
          if lyrics && !covered { Karaoke(p:p,look:look).frame(width:w > 570 ? w * 0.475:w-12).transition(.opacity) }
        }.frame(width:w,height:h).padding(.top,focus ? 0 : 32)
        }
      }
      HStack(spacing:8) {
        Button("Return to browsing",systemImage:"chevron.down") {
          withAnimation(motion) { focus = false; d.back() }
        }.buttonStyle(.glass).labelStyle(.iconOnly).help("Return to browsing (Esc)")
        Spacer()
        if p.streaming, let id=p.uri, id.wholeMatch(of:/[A-Za-z0-9_-]{11}/) != nil {
          Button("Music video",systemImage:"play.rectangle") {
            if p.playing || p.connecting { p.control(.toggle) }
            watch = VideoOption(id:id,title:"Current recording")
          }.buttonStyle(.glass).controlSize(.large)
            .disabled(p.soundspace.active)
            .help(p.soundspace.active ? "Leave Soundspace before watching a video" : "Pause audio and watch this track on YouTube")
        }
        Menu {
          Picker("View",selection:mood) {
            Label("Artwork",systemImage:"photo").tag(Mood.artwork)
            Label("Split View",systemImage:"rectangle.split.2x1").tag(Mood.split)
            Label("Cinematic",systemImage:"rectangle.inset.filled").tag(Mood.cinematic)
          }.pickerStyle(.inline)
          Divider()
          Button("Lyrics Style…",systemImage:"textformat",action:editLyrics)
        } label:{
          Label("Mood",systemImage:"swatchpalette").fontWeight(.semibold)
        }.buttonStyle(.glass).controlSize(.large).fixedSize()
          .help("Choose a view or customise lyrics")
      }.padding(3)
    }
  }

  var pages:some View {
    ZStack {
      Color.clear.allowsHitTesting(false).accessibilityHidden(true)
      if !d.now && d.path.isEmpty {
        if d.tab == .soundspace { SoundspacePage(p:p,room:p.soundspace) }
        if d.tab == .home { DiscoveryView(p:p,exploring:false) }
        if d.tab == .explore { DiscoveryView(p:p,exploring:true).task { await d.charts() } }
      }
      if d.visited.contains(.library) {
        MyLibrary(p:p).visiblePage(!d.now && d.tab == .library && d.path.isEmpty)
      }
      if !d.now, let page=d.path.last {
        DetailView(p:p,page:page).id(page.id)
      }
    }
    .overlay {
      if d.now && p.info != nil {
        VStack(spacing:10) {
          player
          if lyrics && (!p.sheet.credit.isEmpty || (p.online && p.streaming)) {
            LyricFooter(p:p).frame(height:22)
          }
        }.transition(.opacity)
      }
    }.animation(motion,value:d.path.last?.id)
  }

  private var playerSurface: some View {
    VStack(spacing:14) {
      VStack(spacing:14) {
      header
      HStack(spacing:18) {
        pages.frame(maxWidth:.infinity,maxHeight:.infinity)
        if queue && !narrowQueue && p.info != nil {
          QueuePanel(p:p,close:{ withAnimation(motion) { queue = false } },openFiles:openFiles)
            .transition(.move(edge:.trailing).combined(with:.opacity))
        }
      }
      .onGeometryChange(for:Bool.self) { $0.size.width < 840 } action: { narrow in
        narrowQueue = narrow
        if narrow { queue = false }
      }
      .overlay(alignment:.trailing) {
        if narrowQueue && queue && p.info != nil {
          QueuePanel(p:p,close:{ queue = false },openFiles:openFiles)
            .background(.ultraThickMaterial,in:.rect(cornerRadius:20))
        }
      }
      .overlay(alignment:.bottom) {
        if !p.status.isEmpty && (!p.connecting || showWait) {
          Text(p.status).font(.caption).padding(.horizontal,12).padding(.vertical,6)
            .background(.black.opacity(0.62),in:Capsule()).allowsHitTesting(false)
        }
      }
      .overlay { if d.showingSuggestions { Color.clear.contentShape(Rectangle()).onTapGesture { closeSearch() } } }

      if !p.error.isEmpty {
        HStack {
          Text(p.error).lineLimit(2)
          Button("Dismiss") { p.error = "" }
        }.font(.callout)
      }
      }
      .opacity(covered ? 0:1)
      .disabled(covered).allowsHitTesting(!covered).accessibilityHidden(covered)
      .overlay {
        if let accounts,covered {
          AccountPanel(accounts:accounts)
            .environment(\.colorScheme,.dark)
            .clipShape(.rect(cornerRadius:20))
            .overlay(RoundedRectangle(cornerRadius:20).strokeBorder(.white.opacity(0.16)).allowsHitTesting(false))
            .transition(.opacity)
        }
      }
      .animation(reduced ? nil:.easeOut(duration:0.18),value:covered)
      if p.info != nil {
        PlayBar(p:p,lyrics:$lyrics,focus:$focus,queue:$queue,art:art,open:showPlayer)
          .anchorPreference(key:PlayBarBounds.self,value:.bounds) { $0 }
      }
    }
    .padding(.horizontal,32).padding(.top,14).padding(.bottom,28)
    .frame(minWidth:750,minHeight:520)
    .background {
      if immersive {
        CinematicBackdrop(p:p,look:look).ignoresSafeArea()
      } else { Aura(p:p,look:look,nowPlaying:d.now,miniature:covered,browsing:true) }
    }
    .foregroundStyle(.white).environment(\.colorScheme,.dark).preferredColorScheme(.dark)
    .onAppear { if p.info == nil && p.source == "Preview" { p.select("YouTube Music") } }
    .task(id:p.connecting ? p.selectionID:nil) {
      showWait=false
      if p.connecting {
        try? await Task.sleep(for:.milliseconds(190))
        if !Task.isCancelled { showWait=true }
      }
    }
    .task { await d.discover() }
    .task(id:seed?.uri) { await d.personalise(seed) }
    .onChange(of:focus) { _,new in if new { showPlayer() } }
    .onChange(of:d.now) { _,now in if !now { focus = false } }
    .onChange(of:d.showingSuggestions) { _,showing in if !showing { typing = false } }
    .onChange(of:p.info == nil) { if p.info == nil { d.now=false } }
    .onChange(of:p.source) { focus = false; queue = false }
    .background {
      HStack {
        Button("Focus search") {
          focus = false
          Task { @MainActor in
            await Task.yield()
            typing = true
            d.showingSuggestions = true
            d.suggest()
          }
        }.keyboardShortcut("k")
        Button("Back",action:back).keyboardShortcut(.escape,modifiers:[])
      }.disabled(covered).opacity(0).accessibilityHidden(true)
    }
    .defaultFocus($typing,false)
    // The modal owns the keyboard, pointer and accessibility focus. Keep
    // the player mounted so its clock, navigation and queue aren't reset.
    .disabled(editor != nil)
    .allowsHitTesting(editor == nil)
    .accessibilityHidden(editor != nil)
    .overlayPreferenceValue(PlayBarBounds.self) { bar in
      if let edit=editor {
        GeometryReader { geo in
          let layout = StylePanelLayout(size:geo.size, barTop:bar.map { geo[$0].minY },
                                        expanded:edit.expanded)
          StylePanel(p:p,session:edit,layout:layout,close:closeEditor)
        }
      }
    }
  }
  var body:some View {
    playerSurface.tint(Color(rgb:p.accent)).animation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil:.easeInOut(duration:0.5),value:p.accent).onChange(of:accounts?.editFromSettings,initial:true){if accounts?.editFromSettings == true {accounts?.editFromSettings=false; editLyrics()}}
    .background(PlayerAnchor(accounts:accounts,pinned:pinMain))
    .onChange(of:covered) {
      if covered { resumeSearch=typing; typing=false; options=false }
      else if resumeSearch { typing=true;resumeSearch=false }
    }
    .onDisappear { if editor != nil { closeEditor(save:false) } }
    .onExitCommand(perform:back)
    .sheet(isPresented:Binding(get:{watch != nil},set:{if !$0 {watch=nil}})) {
      if let watch { WatchSheet(source:watch,p:p) }
    }
    .sheet(isPresented:Binding(get:{p.addSelection != nil},set:{if !$0{p.addSelection=nil}})){AddToMix(p:p,songs:p.addSelection ?? [])}
    .onChange(of:look){_,new in p.library.edit([.preference("look",new.rawValue)])}
    .onChange(of:lyrics){_,new in p.library.edit([.preference("lyricsVisible",String(new))])}
  }
}

extension View {
  func visiblePage(_ shown:Bool) -> some View {
    opacity(shown ? 1:0).allowsHitTesting(shown).accessibilityHidden(!shown)
  }
}


extension View {
  func crystal() -> some View {
    modifier(PlayerGlass(shape:Capsule()))
  }
}

private struct PlayerAnchor:NSViewRepresentable {
  let accounts:Accounts?
  let pinned:Bool
  func makeNSView(context:Context)->NSView { Anchor(accounts) }
  func updateNSView(_ view:NSView,context:Context) {
    (view as? Anchor)?.pinned=pinned
  }
  final class Anchor:NSView {
    weak var accounts:Accounts?
    var pinned=false {didSet{if oldValue != pinned {window?.level=pinned ? .floating:.normal}}}
    private var monitor:Any?
    init(_ accounts:Accounts?) { self.accounts=accounts;super.init(frame:.zero) }
    required init?(coder:NSCoder){nil}
    override func viewDidMoveToWindow(){
      super.viewDidMoveToWindow()
      if let monitor {NSEvent.removeMonitor(monitor);self.monitor=nil}
      guard let window,let accounts else{return}
      accounts.attachPlayer(window)
      window.level=pinned ? .floating:.normal
      monitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
        guard let self, let accounts=self.accounts, accounts.showingSettings,
              let window=self.window,window.isKeyWindow,window.attachedSheet==nil,
              !accounts.player.editingStyle,
              event.modifierFlags.intersection(.deviceIndependentFlagsMask)==[.command],
              event.charactersIgnoringModifiers=="w" else{return event}
        accounts.closeSettings()
        return nil
      }
    }
  }
}

private struct PlayerGlass<S:InsettableShape>:ViewModifier {
  let shape:S
  @Environment(\.accessibilityReduceTransparency) var solid
  @Environment(\.colorSchemeContrast) var contrast
  func body(content:Content)->some View {
    let high=contrast == .increased
    Group {
      if solid || high {
        content.background(Color(white:0.14),in:shape)
      } else {
        content.background(.white.opacity(0.035),in:shape)
          .glassEffect(.regular,in:shape)
      }
    }.overlay {
      shape.strokeBorder(LinearGradient(colors:[.white.opacity(high ? 0.75:0.32),.white.opacity(high ? 0.5:0.04),.white.opacity(0.17)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:high ? 1.5:0.8).allowsHitTesting(false)
    }
  }
}
extension View {
  func scarrlettGlass(_ radius:CGFloat)->some View {
    modifier(PlayerGlass(shape:RoundedRectangle(cornerRadius:radius,style:.continuous)))
  }
}

import WebKit

private struct WatchPage: NSViewRepresentable {
  let url: URL
  func makeNSView(context: Context) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.mediaTypesRequiringUserActionForPlayback = .all
    let web = WKWebView(frame:.zero,configuration:config)
    web.navigationDelegate = context.coordinator
    web.load(URLRequest(url:url))
    return web
  }
  func makeCoordinator() -> Delegate { Delegate() }
  @MainActor final class Delegate: NSObject, WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
      guard action.targetFrame?.isMainFrame != false else { decisionHandler(.allow); return }
      let url = action.request.url
      let allowed = ["www.youtube.com","m.youtube.com","youtube.com","consent.youtube.com"]
      decisionHandler(url?.scheme == "https" && allowed.contains(url?.host ?? "") ? .allow : .cancel)
    }
  }
  func updateNSView(_ web: WKWebView,context: Context) {}
  static func dismantleNSView(_ web: WKWebView,coordinator: Delegate) {
    web.pauseAllMediaPlayback(completionHandler:nil)
    web.stopLoading()
    web.navigationDelegate = nil
  }
}

private struct WatchSheet: View {
  let source: VideoOption
  let p: Player
  @Environment(\.dismiss) private var dismiss
  @State private var url: URL?
  @State private var choices: [VideoOption] = []
  @State private var loading = true
  @State private var failed = false
  var body: some View {
    VStack(spacing:10) {
      HStack {
        Label("Music video",systemImage:"play.rectangle").font(.headline)
        Spacer()
        if let url {
          Button("Choose video") { self.url=nil }
          Link("Open in browser",destination:url)
        }
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      if let url {
        WatchPage(url:url).id(url).clipShape(.rect(cornerRadius:12))
      } else {
        VStack(alignment:.leading,spacing:14) {
          if loading { ProgressView("Finding the matching video…") }
          else {
            Text(failed ? "Video search unavailable" : choices.isEmpty ? "No paired video found" : "Choose a YouTube video")
              .font(.title2.bold())
            ForEach(choices) { option in
              Button(option.title,systemImage:"play.rectangle") { url=option.link(at:0) }
                .lineLimit(2)
            }
          }
          Button("Watch current recording on YouTube") { url=source.link(at:p.time) }
          Text("Some recordings only show album art. Closing the video leaves the song paused.").foregroundStyle(.secondary)
        }.frame(maxWidth:.infinity,maxHeight:.infinity).buttonStyle(.glass)
      }
    }.padding(16).frame(minWidth:640,idealWidth:960,minHeight:420,idealHeight:640)
      .task(id:source.id) {
        defer { loading=false }
        guard let song=p.info else { return }
        do {
          let result=try await MusicAPI.shared.videos(for:source.id,song:song)
          guard !Task.isCancelled else { return }
          if let pair=result.paired {
            choices=[pair]
            if url == nil { url=pair.link(at:p.time) }
          } else { choices=result.choices }
        } catch { failed=true }
      }
      .onChange(of:p.playing) { if p.playing { dismiss() } }
      .onChange(of:p.uri) { dismiss() }
  }
}
