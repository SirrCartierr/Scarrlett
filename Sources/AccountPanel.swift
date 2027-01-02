import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct AccountPanel: View {
  @Bindable var accounts: Accounts
  @State private var globalConfirm = false
  @State private var google: Bool?
  @State private var offline = false
  @State private var history = false
  @State private var resume = false
  private var p: Player { accounts.player }
  private var db: CollectionStore { accounts.store }
  private func dismiss() { accounts.closeSettings() }
  private func escapeSettings() {
    if accounts.editingProfile {dismiss()}
    else if !query.isEmpty {query="";searching=false}
    else if compactWidth && !accounts.compactList {accounts.compactList=true}
    else {dismiss()}
  }
  @Environment(\.openWindow) private var openWindow
  @State private var retry = 0
  @AppStorage("previousAccent") private var previousAccent = -1
  private var query: String {
    get { accounts.settingsQuery }
    nonmutating set { accounts.settingsQuery = newValue }
  }
  @State private var compactWidth=false
  @State private var selection = 0
  @State private var submit = 0
  @FocusState private var searching: Bool
  @AppStorage("profile.name") private var name = ""
  @AppStorage("profile.photo") private var photo = Data()
  @AppStorage("look") private var look = Look.original
  @AppStorage("motion") private var motion = true
  @AppStorage("brightness") private var brightness = 0.78
  @AppStorage("lyricsVisible") private var visible = true
  @AppStorage("showRemaining") private var remaining = false
  @AppStorage("listeningSeconds") private var seconds = 0.0
  @AppStorage("startup") private var startup = "Home"
  @AppStorage("uiLanguage", store: .standard) private var language = "system"
  @AppStorage("profileAccent") private var accent = Palette.gold
  @AppStorage("miniWidth") private var miniWidth = 490.0
  @AppStorage("floating") private var floating = true
  @AppStorage("gapless") private var gapless = true
  @AppStorage("fade") private var fade = 0.0
  @AppStorage("preferStreamEffects") private var preferStreamEffects=false
  @AppStorage("quality") private var quality = "Best available"
  @AppStorage("streamNormalize") private var streamNormalize=false
  @AppStorage("streamBoost") private var streamBoost=0
  @AppStorage("normalize") private var normalize = false
  @AppStorage("pinMain") private var pinMain = false
  @AppStorage("allSpaces") private var allSpaces = false
  @AppStorage("mono") private var mono=false
  @AppStorage("crossfeed") private var crossfeed=0
  @AppStorage("balance") private var balance=0.0
  @AppStorage("miniSnap") private var snap=false
  @AppStorage("miniScroll") private var scrollMode="Volume"
  @State private var showOutputs=false
  @AppStorage("volumeStep") private var volumeStep=5
  @AppStorage("logVolume") private var logVolume=false
  @AppStorage("skipTail") private var skipTail=false
  @AppStorage("fadeToggle") private var fadeToggle=false
  @AppStorage("pauseMs") private var pauseMs=200
  @AppStorage("resumeMode") private var resumeMode="Off"
  @AppStorage("remotePickup") private var remotePickup=false
  @AppStorage("doublePlay") private var doublePlay=false
  @AppStorage("systemPlayback") private var systemPlayback=true
  @AppStorage("systemLyricArt") private var systemLyricArt=false
  @AppStorage("keepAwake") private var keepAwake=false
  @AppStorage("smartCycle") private var cycle=false
  @AppStorage("mixInterval") private var interval=3
  @AppStorage("balancedQueue") private var balanced=false
  @AppStorage("appendQueue") private var appendQueue=false
  @AppStorage("keepRequests") private var keepRequests=false
  @AppStorage("miniDesign") private var miniDesign="Classic"
  @AppStorage("miniOpacity") private var miniOpacity=1.0
  @AppStorage("miniExtended") private var extended=false
  @AppStorage("miniHide") private var hideMini=true
  @AppStorage("autoMini") private var autoMini=false
  @AppStorage("miniReading") private var miniReading="Original"
  @AppStorage("skipDisliked") private var skipDisliked=false
  @AppStorage("waveform") private var waveform=false
  @AppStorage("nextLyric") private var nextLyric = false
  @AppStorage("seekHandle") private var seekHandle = false
  @AppStorage("flatBackdrop") private var flatBackdrop = false
  @AppStorage("eqDisabled") private var eqDisabled = false
  @AppStorage("bass") private var bass = 0.0
  @AppStorage("mid") private var mid = 0.0
  @AppStorage("treble") private var treble = 0.0
  private var account: some View {
    VStack(alignment: .leading, spacing: 14) {
      if let session = accounts.session {
        Text(session.user.email ?? "Scarrlett library").font(.headline)
        if accounts.busy {
          if accounts.signingIn {Text("Waiting for Google…")} else {Text("Syncing…")}
        } else if !db.pending.isEmpty {
          Text("\(db.pending.count) changes waiting to sync").foregroundStyle(.secondary)
        } else if let last = accounts.lastSync, accounts.note.isEmpty, db.conflicts.isEmpty {
          Text("Synced " + last.formatted()).foregroundStyle(.secondary)
        }
        if let other = accounts.profileConflict {
          Text("Profile changed on another Mac").bold()
          HStack {
            ProfileAvatar(data: other.photo, size: 40)
            Text(other.name)
          }
          HStack {
            Button("Keep this Mac") { accounts.resolveProfile(local: true) }
            Button("Use cloud") { accounts.resolveProfile(local: false) }
          }
        }
        if !db.conflicts.isEmpty {
          ForEach(db.conflicts, id: \.self) { key in
            VStack(alignment: .leading) {
              Text("Changed on both Macs · " + key.prefix(28)).font(.callout)
              HStack {
                Button("Keep this Mac") {
                  db.resolve(key, keepMine: true)
                  p.restoreLibrary()
                  accounts.sync()
                }
                Button("Use cloud") {
                  db.resolve(key, keepMine: false)
                  p.restoreLibrary()
                  accounts.sync()
                }
              }
            }
          }
        }
        if accounts.mergePrompt {
          let source = accounts.guest.library
          let items = source.transferable
          Text("Bring your guest saves to this account?").font(.headline)
          Text(
            "\(accounts.guest.likes.items.compactMap(SavedRecording.init).count) likes · \(source.mixes.count) playlists · \(source.pins.count) saved collections"
          )
          Text(
            "\(items.filter{db.rows[$0.key] != nil}.count) existing items or removals stay unchanged. Guest saves remain on this Mac."
          ).font(.callout).foregroundStyle(.secondary)
          HStack {
            Button("Merge my saves") { accounts.merge(true) }
            Button("Keep separate") { accounts.merge(false) }
          }
        } else if !accounts.guest.library.transferable.isEmpty {
          Button("Review guest saves…") { accounts.mergePrompt = true }
        }
        Divider()
        HStack {
          if accounts.pendingSessionSave {
            Button("Save refreshed session…") { accounts.saveSession() }.disabled(accounts.busy)
              .help("Save this sign-in before quitting to avoid signing in again.")
          }
          Button("Sync Now") { accounts.sync() }
          Button("Export Library…") { LibraryBackup.save(db) }
        }
        Divider()
        HStack {
          Button("Sign Out on This Mac") { accounts.signOut() }
          Menu("More") {
            Button("Sign In Again…") { accounts.signIn() }
            Button("Sign Out Everywhere…") { globalConfirm = true }
          }.fixedSize()
        }
      } else if accounts.needsUnlock {
        Text("Your saved library is locked. Guest changes stay separate.")
        Text(SavedAccess.tip).font(.callout)
        Button("Unlock saved account…") { accounts.unlockAccount() }.disabled(accounts.busy).help(SavedAccess.tip)
      } else {
        Text("Take your library to another Mac").font(.headline)
        Text(
          "Save likes, personal playlists, albums, artists and lyric styles to a private Scarrlett account. Your local audio and lyric files stay on this Mac."
        ).fixedSize(horizontal: false, vertical: true)
        if accounts.busy {
          HStack {
            ProgressView().controlSize(.small)
            Text("Waiting for Google…")
          }
        } else if google == true && !offline {
          Button {
            accounts.signIn()
          } label: {
            Label("Continue with Google", systemImage: "person.badge.key.fill")
              .font(.headline).foregroundStyle(.white).padding(.horizontal, 16).padding(
                .vertical, 10
              )
              .background(Color(rgb: p.accent).opacity(0.42), in: Capsule()).crystal()
          }.buttonStyle(.plain)
        }
        if offline {
          Text("Couldn’t check Google sign-in. Check your connection and try again.")
          Button("Retry sign-in check") { retry += 1 }
        } else if google == false {
          Text(
            "Google sign-in isn’t enabled for this build yet. Your library is saved on this Mac."
          ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        } else if google == nil {
          Text("Checking sign-in availability…").foregroundStyle(.secondary)
        }
        Button("Keep using Scarrlett without an account") { dismiss() }
        Button("Export Library…") { LibraryBackup.save(db) }
      }
      if !accounts.note.isEmpty { Text(accounts.note).foregroundStyle(.secondary) }
      if !db.issue.isEmpty { Text(db.issue).foregroundStyle(Palette.champagne) }
    }.buttonStyle(CollectionButton()).disabled(accounts.busy)
      .task(id: retry) {
        if accounts.session == nil {
          offline = false
          google = nil
          do {
            let enabled = try await Cloud.googleEnabled()
            if !Task.isCancelled { google = enabled }
          } catch { if !Task.isCancelled { offline = true } }
        }
      }
      .confirmationDialog("Sign out on all devices?", isPresented: $globalConfirm) {
        Button("Sign Out Everywhere", role: .destructive) { accounts.signOut(all: true) }
      }
  }
  private var privacy: some View {
    VStack(alignment: .leading, spacing: 16) {
      if accounts.session != nil {
        Toggle("Sync recently played songs", isOn: consent("syncHistory", $history))
        Toggle("Sync my playback position and queue", isOn: consent("syncResume", $resume))
        if resume, case .resume(let point) = db.rows["resume"]?.value {
          Button("Resume later · " + point.song.song.title) {
            p.restorePosition(point)
            returnToPlayer()
          }.lineLimit(1)
        }
      } else {
        Text("Guest saves stay on this Mac. Sign in to choose what syncs.")
      }
      Button("Export Library…") { LibraryBackup.save(db) }
      Link(
        "Privacy",
        destination: URL(
          string: "https://github.com/SirrCartierr/Scarrlett/blob/main/Docs/Privacy.md")!)
    }.disabled(accounts.busy)
  }
  func consent(_ key: String, _ state: Binding<Bool>) -> Binding<Bool> {
    Binding(
      get: { state.wrappedValue },
      set: { enabled in
        state.wrappedValue = enabled
        db.defaults.set(enabled, forKey: key)
        if enabled {
          if key == "syncHistory" {
            db.edit([.history(p.recent.compactMap(SavedRecording.init))])
          } else {
            p.savePosition()
          }
        } else {
          db.edit([], remove: [key == "syncHistory" ? "history" : "resume"])
        }
      })
  }
  private var status: String {
    if !db.issue.isEmpty { return db.issue }
    if accounts.mergePrompt { return "Review guest saves" }
    if accounts.session == nil { return "Saved on this Mac" }
    if accounts.signingIn {return "Waiting for Google…"}
    if accounts.busy { return "Syncing…" }
    if !db.conflicts.isEmpty { return "Review conflicting edits" }
    if !accounts.note.isEmpty { return accounts.note }
    if accounts.pendingProfile { return "Profile waiting to sync" }
    if !db.pending.isEmpty { return "\(db.pending.count) changes waiting to sync" }
    if let last = accounts.lastSync {
      return "Synced " + last.formatted(.relative(presentation: .named))
    }
    return "Waiting for first sync"
  }

  private func returnToPlayer() {
    dismiss()

  }

  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
  @Environment(\.colorSchemeContrast) private var contrast
  private var profileVisible: Bool { accounts.settingsPage == .profile && query.isEmpty }
  private var displayName: String {
    name.isEmpty ? (accounts.session == nil ? "Guest" : "Listener") : name
  }
  private var identity: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack(spacing: 18) {
        ProfilePortrait(data: photo, name: displayName, accent: accent)
        VStack(alignment: .leading, spacing: 5) {
          Text(displayName).font(.system(size: 29, weight: .bold, design: .rounded)).lineLimit(2)
            .minimumScaleFactor(0.72)
          if let email = accounts.session?.user.email {
            Text(email).foregroundStyle(.white.opacity(0.8)).textSelection(.enabled).lineLimit(2)
          }
          Button {
            accounts.settingsPage = .account
          } label: {
            Label(status, systemImage: accounts.session == nil ? "internaldrive" : "icloud")
              .font(.callout.weight(.medium)).foregroundStyle(.white.opacity(0.85))
          }.buttonStyle(.plain)
        }
      }
      HStack(spacing: 10) {
        Button {
          accounts.editingProfile = true
        } label: {
          Label("Edit Profile", systemImage: "pencil").padding(.horizontal, 4)
        }
        .buttonStyle(.plain).padding(.horizontal, 12).padding(.vertical, 8).background(
          Color(rgb: p.accent).opacity(0.48), in: Capsule()
        ).crystal().disabled(accounts.busy)
        Button(accounts.needsUnlock ? "Unlock account…" : (accounts.session == nil ? "Sign-in options" : "Account & Sync")) {
          if accounts.needsUnlock { accounts.unlockAccount() } else { accounts.settingsPage = .account }
        }
        .buttonStyle(.plain).padding(.horizontal, 14).padding(.vertical, 8).crystal()
      }.controlSize(.large)
      if accounts.session == nil {
        Text(
          "Sign in to sync your likes, playlists and lyric styles between Macs. You can keep listening as a guest."
        )
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
    }.frame(maxWidth: .infinity, alignment: .leading).padding(22).settingsGlass()
  }

  private var listening: some View {
    VStack(alignment: .leading, spacing: 10) {
      Label("Listening on this Mac", systemImage: "waveform").font(.headline)
      Text("\(Int(seconds)/3600) h \(Int(seconds/60)%60) min").font(
        .system(size: 26, weight: .bold, design: .rounded)
      ).monospacedDigit()
      Text("\(p.recent.count) recent tracks").foregroundStyle(.secondary)
    }.frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading).padding(18).settingsGlass()
  }

  private var favourites: some View {
    let artists = Dictionary(
      grouping: p.likes.items.filter { !$0.song.artist.isEmpty && $0.song.artist != "Local audio" },
      by: { $0.song.artist })
    let top = artists.keys.sorted { a, b in
      let x = artists[a]?.count ?? 0
      let y = artists[b]?.count ?? 0
      return x == y ? a < b : x > y
    }
    return VStack(alignment: .leading, spacing: 10) {
      Label("Favourite artists", systemImage: "music.mic").font(.headline)
      Text(top.isEmpty ? "Like songs to see your favourites here." : "Based on liked songs")
        .foregroundStyle(.secondary)
      ForEach(Array(top.prefix(5).enumerated()), id: \.element) { rank, artist in
        HStack {
          Text("\(rank+1)").foregroundStyle(.secondary).monospacedDigit()
          Text(artist).fontWeight(.medium).lineLimit(2)
          Spacer()
          Text(String(artists[artist]?.count ?? 0)).monospacedDigit().padding(.horizontal, 9)
            .padding(.vertical, 3).crystal()
        }
      }
    }.frame(maxWidth: .infinity, minHeight: 90, alignment: .topLeading).padding(18).settingsGlass()
  }

  @State private var profileColumns = 5
  private var profile: some View {
    VStack(alignment: .leading, spacing: 20) {
      identity
      Text("Your library").font(.title3.bold()).padding(.leading, 4)
      LazyVGrid(
        columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: profileColumns),
        spacing: 12
      ) {
        ForEach(LibrarySection.allCases, id: \.self) { section in
          Button {
            p.browser.showLibrary(section)
            returnToPlayer()
          } label: {
            VStack(spacing: 7) {
              Image(systemName: section.symbol).font(.title3).foregroundStyle(Color(rgb: p.accent))
              Text(String(section.profileCount(p))).font(.title.bold().monospacedDigit())
              Text(LocalizedStringKey(section.rawValue)).font(.callout.weight(.medium)).lineLimit(2)
                .multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity, minHeight: 90).padding(.vertical, 10).contentShape(
              Rectangle())
          }.buttonStyle(.plain).settingsGlass(interactive: true)
        }
      }
      .onGeometryChange(for: Int.self) {
        $0.size.width >= 555 ? 5 : 3
      } action: {
        profileColumns = $0
      }
      LazyVGrid(
        columns: [GridItem(.adaptive(minimum: 264), spacing: 14)], alignment: .leading, spacing: 14
      ) {
        listening
        favourites
      }
    }
  }

  private var profileEditor:some View {
    ScrollView {
      ProfileEditor(name:name, photo:photo, synced:accounts.session != nil,
        close:{accounts.editingProfile=false}, request:accounts.closeRequest) {
          accounts.saveProfile($0,$1)
        }
    }.frame(maxWidth:.infinity)
  }

  private func listeningHeading(_ label:LocalizedStringKey)->some View {
    VStack(alignment:.leading,spacing:14) {
      Divider()
      Text(label).font(.headline).accessibilityAddTraits(.isHeader)
    }.padding(.top,6)
  }
  private func settingSwitch(_ item: SettingItem, _ value: Binding<Bool>) -> some View {
    HStack {
      Text(LocalizedStringKey(item.rawValue)).fixedSize(horizontal: false, vertical: true)
      Spacer()
      Toggle(item.rawValue, isOn: value).labelsHidden()
    }
  }

  private func equalizer(_ title: String, _ value: Binding<Double>) -> some View {
    Slider(value: value, in: -12...12, step: 1) {
      Text("\(title) · \(Int(value.wrappedValue)) dB").frame(width: 135, alignment: .leading)
    }.onChange(of: value.wrappedValue) { p.applyEffects() }
  }
  private func choice<Value: Hashable>(
    _ title: LocalizedStringKey, _ binding: Binding<Value>, _ values: [Value],
    label: @escaping (Value) -> String
  ) -> some View {
    HStack {
      Text(title)
      Spacer()
      Menu {
        Picker(title, selection: binding) {
          ForEach(values, id: \.self) { value in Text(LocalizedStringKey(label(value))).tag(value) }
        }.pickerStyle(.inline)
      } label: {
        HStack {
          Text(LocalizedStringKey(label(binding.wrappedValue))).lineLimit(1)
          Image(systemName: "chevron.up.chevron.down").font(.caption)
        }.foregroundStyle(.white).padding(.horizontal, 14).padding(.vertical, 7).crystal()
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(title)
    }
  }
  @ViewBuilder private func control(_ item: SettingItem) -> some View {
    @Bindable var player = p
    switch item {
    case .language:
      choice("Language", $language, ["system", "en", "ms"]) {
        ["system": "System", "en": "English", "ms": "Bahasa Melayu"][$0] ?? $0
      }
    case .startup:
      choice("Open on", $startup, [Destination.home, .explore, .player, .library].map(\.rawValue)) {
        $0
      }
    case .pinMain: settingSwitch(item, $pinMain)
    case .allSpaces: settingSwitch(item, $allSpaces)
    case .nextLyric:
      settingSwitch(item,$nextLyric)
      choice("Mini lyrics",$miniReading,["Original","Translation","Paired"]){$0}
      Toggle("Show mini player when switching apps",isOn:$autoMini)
    case .seekHandle: settingSwitch(item, $seekHandle)
    case .flatBackdrop: settingSwitch(item, $flatBackdrop)
    case .eqDisabled: settingSwitch(item, $eqDisabled).onChange(of:eqDisabled){p.applyEffects()}
    case .login: LoginPreference()
    case .storage: DownloadLibrary(p: p)
    case .maintenance: Maintenance(p: p)
    case .theme:
      HStack {
        Circle().fill(Color(rgb:p.accent)).frame(width:18,height:18)
        Picker("Accent",selection:$player.tintMode) {
          Text("Follow artwork").tag("art")
          Text("Scarrlett Red").tag("red")
          Text("Custom").tag("custom")
        }
      }
      Text("Follow artwork uses the cover colours and keeps them steady across an album.").foregroundStyle(.secondary)
      Button("Reset appearance") {look = .original;brightness=0.78;motion=true;accent=Palette.gold;p.customTint=accent;p.tintMode="art";flatBackdrop=false;seekHandle=false}
      if previousAccent >= 0 { Button("Restore Previous Accent"){accent=previousAccent;p.customTint=accent;p.tintMode="custom"} }
      ThemeEditor(look: $look, brightness: $brightness, motion: $motion, accent: Binding(get:{p.customTint},set:{value in accent=value;p.customTint=value;p.tintMode="custom"}))
    case .size:
      Slider(value: $miniWidth, in: 460...720, step: 10) { Text("Width · \(Int(miniWidth)) pt") }
    case .floating:
      settingSwitch(item, $floating)
      Button("Reset mini player"){miniWidth=490;floating=true;allSpaces=false;nextLyric=false;autoMini=false;miniReading="Original";miniDesign="Classic";miniOpacity=1;extended=false;hideMini=true;snap=false;scrollMode="Volume"}
    case .auto:
      settingSwitch(item,$player.autoplay)
      Text("Pick a song to start a fresh queue. Autoplay finds similar music when it ends.")
        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
      choice("On launch",$resumeMode,["Off","Restore paused","Continue"]){$0}
      if resumeMode=="Continue" {Text("Playback starts when Scarrlett is active.").font(.caption).foregroundStyle(.secondary)}
      if accounts.session != nil && resume {ListeningSwitch("Resume a synced queue when idle",isOn:$remotePickup)}
      listeningHeading("Lock Screen & Control Centre")
      ListeningSwitch("Show playback controls",isOn:$systemPlayback)
      if systemPlayback {
        ListeningSwitch("Show current lyric on artwork",isOn:$systemLyricArt)
        Text("Anyone can see this line where macOS shows the artwork. Wake your Mac to use the controls.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
      }
      listeningHeading("Queue")
      ListeningSwitch("Double-click to play",isOn:$doublePlay)
      ListeningSwitch("Add to Queue plays next",isOn:Binding(get:{!appendQueue},set:{appendQueue = !$0}))
      ListeningSwitch("Keep manual requests across collections",isOn:$keepRequests)
      ListeningSwitch("Skip disliked songs",isOn:$skipDisliked)
      listeningHeading("Shuffle")
      ListeningSwitch("Space out artists and albums",isOn:$balanced)
      ListeningSwitch("Show Smart Shuffle in the player",isOn:$cycle).onChange(of:cycle){if !cycle {p.smartMix=false}}
      ListeningSwitch("Smart Shuffle",isOn:$player.smartMix)
      if p.smartMix {
        HStack {Text("Suggest after \(interval) songs");Spacer();Stepper("Interval",value:$interval,in:1...10).labelsHidden().onChange(of:interval){p.refreshSmartMix()}}
      }
      listeningHeading("Discovery")
      DiscoveryPreferences(browser:p.browser)
    case .time:
      settingSwitch(item,$remaining)
      ListeningSwitch("Waveform for local files",isOn:$waveform)
    case .gapless:
      ListeningSwitch("Keep display awake during playback",isOn:$keepAwake).onChange(of:keepAwake){p.manageDisplay()}
      settingSwitch(item, $gapless).onChange(of: gapless) { p.resetTransitions() }
    case .fade:
      ListeningSwitch("Skip silent endings · AAC streams",isOn:$skipTail)
      Text("Skips sustained silence near the end. Hidden tracks may be missed.").font(.caption).foregroundStyle(.secondary)
      Slider(value: $fade, in: 0...12, step: 1) { Text("Crossfade · \(Int(fade)) s") }.onChange(
        of: fade
      ) { p.resetTransitions() }
    case .effects: ListeningEffectsPanel(p:p)
    case .quality:
      if let format=p.formatLabel {Text(format).font(.caption)}
      ListeningSwitch("Prefer streaming effects over continuous playback",isOn:$preferStreamEffects)
        .onChange(of:preferStreamEffects){p.resetTransitions()}
      Text("Applies to the next song. Continuous playback prefers HLS. Choose effects for streaming EQ, volume boost and normalization.").font(.caption).foregroundStyle(.secondary)
      choice("Streaming quality", $quality, ["Best available","Standard","Data saver"]) { $0 }.onChange(
        of: quality
      ) { p.resetTransitions() }
    case .normalize: settingSwitch(item, $normalize).onChange(of: normalize) { p.applyEffects() }
    case .streamNormalize:
      settingSwitch(item,$streamNormalize).onChange(of:streamNormalize){p.applyEffects()}
    case .boost:
      Stepper(streamBoost==0 ? "Off":"+\(streamBoost) dB",value:$streamBoost,in:0...6)
        .onChange(of:streamBoost){p.applyEffects()}
    case .levels:
      StreamLevels(p:p)
    case .eq:
      if p.playingHLS {Text("This HLS stream bypasses the equalizer.").foregroundStyle(.secondary)}
      if p.source=="Local" && p.audio != nil && !(p.audio is LocalDeck) {Text("Basic playback is active. Audio processing is unavailable for this file.").foregroundStyle(.secondary)}
      TenBandPanel(p:p).id(p.eqKey).disabled(eqDisabled)
    case .identity: profile
    case .listens,.remote,.presence: ConnectionsView(p:p,item:item)
    case .sync:
      account
      if accounts.signingIn { Button("Cancel sign-in"){accounts.cancelLogin()} }
    case .data: privacy
    case .updates: UpdatePanel(model:Updates.shared,embedded:true)
    case .keys:
      ForEach(
        [
          "Settings   ⌘,", "Search music   ⌘K", "Open audio or playlist   ⌘O", "Mini player   ⇧⌘M",
          "Search settings   /", "Select result   ↑ ↓ ↩", "Back   Esc", "Close settings   ⌘W", "Play or pause   Space",
        ], id: \.self
      ) { Text($0) }
    case .style:
      choice("Style", $look, Look.allCases) { $0 == .soft ? "Soft" : $0.rawValue }
    case .light: Slider(value: $brightness, in: 0.3...1) { Text("Brightness") }
    case .waves: settingSwitch(item, $motion)
    case .mini:
      choice("Mini player",$miniDesign,["Classic","Pill","Lyrics"]){$0}
      Slider(value:$miniOpacity,in:0.1...1){Text("Background · \(Int(miniOpacity*100))%")}
      ListeningSwitch("Snap to screen edges after dragging",isOn:$snap)
      choice("Scroll action",$scrollMode,["Volume","Seek","Track","Off"]){$0}
      if miniDesign=="Pill" {ListeningSwitch("Keep pill extended",isOn:$extended)}
      if miniDesign != "Classic" {ListeningSwitch("Auto-hide controls",isOn:$hideMini)}
      Button("Open Mini Player") { openWindow(id: "mini") }
    case .routing:
      Button("Mac audio output…"){showOutputs=true}.popover(isPresented:$showOutputs){OutputList(p:p)}
      ListeningSwitch("Mono · AAC streams",isOn:$mono).onChange(of:mono){p.applyEffects()}
      choice("Headphone crossfeed · AAC",$crossfeed,[0,1,2,3]){["Off","Light","Medium","Strong"][$0]}.disabled(mono).onChange(of:crossfeed){p.applyEffects()}
      HStack {
        Text("L")
        Slider(value:$balance,in:-100...100,step:1).accessibilityLabel("Balance").onChange(of:balance){p.applyEffects()}
        Text("R")
        Button("Centre"){balance=0}
      }
      Text("Balance applies to local files and AAC. HLS bypasses these controls.").font(.caption).foregroundStyle(.secondary)
    case .sound:
      ListeningSwitch("Fade when pausing and resuming",isOn:$fadeToggle)
      if fadeToggle {Stepper("Fade · \(pauseMs) ms",value:$pauseMs,in:100...500,step:25)}
      ListeningSwitch("Logarithmic volume",isOn:Binding(get:{logVolume},set:{p.switchCurve($0)}))
      Stepper("Volume step · \(volumeStep)%",value:$volumeStep,in:1...20)
      Slider(
        value: Binding(get: { Double(p.volume) }, set: { p.control(.volume(Int($0.rounded()))) }),
        in: 0...100
      ) { Text("Volume · \(p.volume)%") }
    case .lyrics: settingSwitch(item, $visible)
    case .typography,.companions,.trims,.providers: LyricSettings(p:p,item:item)
    case .editor:
      Button("Edit lyric style…") {
        accounts.editFromSettings = true
      }
    case .online: settingSwitch(item, $player.online)
    case .unison: settingSwitch(item, $player.unison).disabled(!p.online)
    case .better: settingSwitch(item, $player.betterLyrics).disabled(!p.online)
    case .timing:
      if p.info != nil {
        Stepper(
          "This song · advance  \(p.offset,specifier:"%+.1f") s", onIncrement: { p.adjust(p.offset + 0.1) },
          onDecrement: { p.adjust(p.offset - 0.1) })
        Button("Reset timing") { p.adjust(0) }
      } else {
        Text("Play a song to adjust lyric timing.")
      }
    }
  }

  private var results: [SettingItem] { SettingItem.matches(query) }
  private func select(_ item: SettingItem, _ proxy: ScrollViewProxy) {
    accounts.compactList=false
    accounts.settingsPage = item.page
    query = ""
    searching = false
    Task { @MainActor in
      await Task.yield()
      proxy.scrollTo(item, anchor: .center)
    }
  }

  private var sidebar: some View {
    ScrollViewReader { reader in
      ScrollView {
        VStack(alignment:.leading,spacing:3) {navigationGroups}.padding(10)
      }.onChange(of:accounts.settingsPage,initial:true) {
        reader.scrollTo(accounts.settingsPage)
      }
    }.frame(width: 206).settingsGlass().padding(.leading,10).padding(.vertical,10)
  }
  @ViewBuilder private var navigationGroups: some View {
    ForEach(["Personal", "App", "Look", "Listening"], id: \.self) { group in
      Text(LocalizedStringKey(group)).font(.subheadline.bold()).foregroundStyle(.secondary).padding(
        .leading, 10
      )
      .padding(.top, 14)
      ForEach(SettingsPage.allCases.filter { $0.group == group }, id: \.self) { page in
        let active = accounts.settingsPage == page && query.isEmpty
        Button {
          query = ""
          searching = false
          accounts.compactList=false
          accounts.settingsPage = page
        } label: {
          Label {
            Text(LocalizedStringKey(page.rawValue)).fontWeight(.medium)
          } icon: {
            Image(systemName: page.icon).foregroundStyle(active ? Color(rgb: p.accent) : .secondary)
          }
          .frame(maxWidth: .infinity, alignment: .leading).padding(10)
          .contentShape(Capsule())
          .background { if active { Capsule().fill(Color(rgb: p.accent).opacity(0.13)).crystal() } }
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : []).id(page)
      }
    }
  }

  var body: some View {
    GeometryReader { geo in
      let compact = geo.size.width < 796
      let list = compact && accounts.compactList && query.isEmpty
      VStack(spacing: 0) {
        HStack(spacing: 16) {
          TextField("Search settings", text: $accounts.settingsQuery).textFieldStyle(.plain)
            .padding(.leading, 27).padding(.trailing, 12).padding(.vertical, 7)
            .overlay(alignment: .leading) {
              Image(systemName: "magnifyingglass").padding(.leading, 9).foregroundStyle(.secondary)
                .allowsHitTesting(false)
            }
            .crystal()
            .focused(
              $searching
            ).onSubmit { submit += 1 }
            .frame(width: compact ? 145 : 194).onChange(of: query) { selection = 0 }
            .onKeyPress(.downArrow) {
              selection = min(selection + 1, max(0, results.count - 1))
              return .handled
            }
            .onKeyPress(.upArrow) {
              selection = max(0, selection - 1)
              return .handled
            }
          if !query.isEmpty {
            Button("Clear search",systemImage:"xmark.circle.fill"){query=""}.labelStyle(.iconOnly).buttonStyle(.plain)
          }
          if compact && !list {
            Button("Settings",systemImage:"chevron.left"){query="";accounts.compactList=true}.buttonStyle(.glass)
          } else if list {Text("Settings").bold()}
          if !list {
            Label {
              Text(LocalizedStringKey(query.isEmpty ? accounts.settingsPage.rawValue : "Search"))
                .font(.title3.weight(.semibold)).lineLimit(1)
            } icon: {
              Image(systemName:query.isEmpty ? accounts.settingsPage.icon:"magnifyingglass")
                .foregroundStyle(Color(rgb:p.accent))
            }.accessibilityAddTraits(.isHeader)
          }
          Spacer()
          Button("Close", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly).buttonStyle(.plain).padding(7).crystal()
        }.foregroundStyle(.white).padding(.horizontal,16).padding(.top,12).padding(.bottom,3)
        HStack(spacing: 0) {
          if !compact {
            sidebar
          }
          if list {
            ScrollView {VStack(alignment:.leading,spacing:5){navigationGroups}.padding(16)}
          }
          ScrollViewReader { proxy in
            ScrollView {
              VStack(alignment: .leading, spacing: 16) {
                if query.isEmpty {
                  VStack(alignment: .leading, spacing: 16) {
                    ForEach(accounts.settingsPage.items, id: \.self) { item in
                      if item != accounts.settingsPage.items.first { Divider() }
                      // Only the controls should take keyboard focus, never the entire section.
                      VStack(alignment: .leading, spacing: 8) {
                        control(item)
                        if !item.detail.isEmpty {
                          Text(item.detail).font(.callout).foregroundStyle(.secondary).fixedSize(
                            horizontal: false, vertical: true)
                        }
                      }.frame(maxWidth: .infinity, alignment: .leading).id(item)
                    }
                  }.settingsContent(isProfile: profileVisible).id("heading")
                } else if results.isEmpty {
                  ContentUnavailableView(
                    "No matching settings", systemImage: "magnifyingglass",
                    description: Text("Try photo, backup or lyrics."))
                } else {
                  ForEach(Array(results.enumerated()), id: \.element) { index, item in
                    Button {
                      select(item, proxy)
                    } label: {
                      VStack(alignment: .leading) {
                        Text(LocalizedStringKey(item.rawValue)).bold()
                        Text(LocalizedStringKey(item.page.rawValue)).foregroundStyle(.secondary)
                      }
                      .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                      .padding(5)
                    }.buttonStyle(.plain).settingsGlass(interactive: true)
                      .background {
                        if index == selection {
                          RoundedRectangle(cornerRadius: 22).fill(Color(rgb:p.accent).opacity(0.14))
                        }
                      }
                      .accessibilityAddTraits(index == selection ? .isSelected : [])
                      .id(index)
                  }
                }
              }.frame(maxWidth: 720, alignment: .leading).padding(.horizontal,compact ? 14 : 20).padding(.vertical,10).frame(
                maxWidth: .infinity)
            }.opacity(list ? 0:1).frame(maxWidth:list ? 0:.infinity).clipped().accessibilityHidden(list)
              .onChange(of: selection) { proxy.scrollTo(selection) }
              .onChange(of: accounts.settingsPage) { proxy.scrollTo("heading", anchor: .top) }
              .task(id:Updates.shared.panel) {
                if Updates.shared.panel && accounts.settingsPage == .general {
                  await Task.yield()
                  proxy.scrollTo(SettingItem.updates,anchor:.top)
                  Updates.shared.panel=false
                }
              }
              .onChange(of: submit) {
                if !query.isEmpty, results.indices.contains(selection) {
                  select(results[selection], proxy)
                }
              }
          }
        }
      }
    }.onGeometryChange(for:Bool.self){$0.size.width < 796} action:{compactWidth=$0}
      .disabled(accounts.editingProfile).accessibilityHidden(accounts.editingProfile)
      .overlay {if accounts.editingProfile { ZStack {Color.black.opacity(0.83);profileEditor} }}

      .toggleStyle(.switch).fontDesign(.rounded).tint(Color(rgb: p.accent))
      .background {
        if !reduceTransparency {
          Rectangle().fill(.ultraThinMaterial)
            .overlay {
              ZStack {
                Color.black.opacity(contrast == .increased ? 0.82 : 0.48)
                if contrast != .increased {
                  RadialGradient(colors:[Color(rgb:p.accent).opacity(0.29),.clear],center:.topLeading,startRadius:0,endRadius:580)
                  RadialGradient(colors:[Color(rgb:p.tintMode=="art" ? (p.secondaryTint ?? p.accent):p.accent).opacity(0.24),.clear],center:.bottomTrailing,startRadius:0,endRadius:510)
                }
              }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
        } else {
          Color(rgb: 0x211D1A)
        }
      }.preferredColorScheme(.dark)

      .onKeyPress("/") {
        if accounts.editingProfile || searching || NSApp.keyWindow?.firstResponder is NSTextView { return .ignored }
        searching = true
        return .handled
      }
      .background {
        if !accounts.editingProfile {
          Button("Back in settings",action:escapeSettings)
            .keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
      }
      .onExitCommand(perform:escapeSettings)
      .onChange(of: db.owner, initial: true) {
        history = db.defaults.bool(forKey: "syncHistory")
        resume = db.defaults.bool(forKey: "syncResume")
      }
  }
}

extension LibrarySection {
  @MainActor func profileCount(_ player: Player) -> Int {
    switch self {
    case .liked: player.likes.items.count
    case .playlists: player.library.mixes.count
    default: player.library.pins.filter { $0.type == pinKind?.rawValue }.count
    }
  }
}

enum SettingsPage: String, CaseIterable {
  case profile = "Profile"
  case account = "Account & Sync"
  case connections = "Connections"
  case privacy = "Privacy & Data"
  case general = "General"
  case downloads = "Downloads"
  case advanced = "Advanced"
  case shortcuts = "Keyboard Shortcuts"
  case appearance = "Appearance"
  case mini = "Mini Player"
  case playback = "Playback"
  case sound = "Sound"
  case equalizer = "Equalizer"
  case lyrics = "Lyrics"
  var group: String {
    switch self {
    case .profile, .account, .connections, .privacy: "Personal"
    case .general, .shortcuts, .downloads, .advanced: "App"
    case .appearance, .mini: "Look"
    default: "Listening"
    }
  }
  var icon: String {
    switch self {
    case .profile: "person.crop.circle"
    case .connections: "link"
    case .account: "icloud"
    case .privacy: "lock.shield"
    case .downloads: "arrow.down.circle"
    case .advanced: "wrench.and.screwdriver"
    case .general: "gearshape"
    case .shortcuts: "keyboard"
    case .appearance: "paintpalette"
    case .mini: "pip"
    case .playback: "play"
    case .equalizer: "slider.vertical.3"
    case .sound: "speaker.wave.2"
    case .lyrics: "music.mic"
    }
  }
  var items: [SettingItem] {
    switch self {
    case .profile: [.identity]
    case .account: [.sync]
    case .connections: [.listens,.remote,.presence]
    case .privacy: [.data]
    case .downloads: [.storage]
    case .advanced: [.maintenance]
    case .general: [.language, .startup, .login, .pinMain, .updates]
    case .shortcuts: [.keys]
    case .appearance: [.style, .theme, .light, .waves, .flatBackdrop, .seekHandle]
    case .mini: [.mini, .size, .allSpaces, .nextLyric, .floating]
    case .playback: [.auto, .gapless, .fade,.effects, .time]
    case .sound: [.sound,.routing, .levels, .streamNormalize, .boost, .quality, .normalize]
    case .equalizer: [.eqDisabled,.eq]
    case .lyrics: [.lyrics, .typography, .editor, .companions, .trims, .timing, .online, .unison, .better, .providers]
    }
  }
}

enum SettingItem: String, CaseIterable {
  case pinMain = "Keep main window on top"
  case allSpaces = "Show mini player on all desktops"
  case nextLyric = "Show the next lyric"
  case seekHandle = "Always show seek handle"
  case flatBackdrop = "Solid black background"
  case eqDisabled = "Bypass equalizer"
  case routing = "Output and balance"
  case levels = "Stream levels"
  case boost = "Stream volume boost"
  case streamNormalize = "Normalize streaming audio"
  case identity = "Name, photo and library"
  case listens = "Listening services"
  case remote = "Devices"
  case presence = "Discord"
  case sync = "Sign-in and library sync"
  case data = "Sync preferences and export"
  case language = "Language"
  case startup = "Open on"
  case login = "Launch at login"
  case storage = "Download folder and offline files"
  case maintenance = "Clear cache and diagnostics"
  case theme = "Custom theme and accent colour"
  case size = "Mini player width"
  case floating = "Always on top"
  case auto = "Autoplay recommendations"
  case effects = "Speed and effects"
  case gapless = "Gapless playback"
  case fade = "Crossfade"
  case quality = "Streaming quality"
  case normalize = "Normalize local audio"
  case eq = "Equalizer"
  case updates = "Check for updates"
  case keys = "Keyboard shortcuts"
  case style = "Style"
  case light = "Brightness"
  case waves = "Animate waves and album colours"
  case mini = "Mini player"
  case time = "Show remaining time"
  case sound = "Volume"
  case lyrics = "Show lyrics"
  case typography = "Typography and line changes"
  case companions = "Translation and romanization"
  case trims = "Lyrics timing"
  case providers = "Lyrics sources"
  case editor = "Lyric style"
  case online = "Online lyric lookup"
  case unison = "Also search Unison"
  case better = "Better Lyrics"
  case timing = "Timing"
  var page: SettingsPage { SettingsPage.allCases.first { $0.items.contains(self) }! }
  var detail: String {
    switch self {
    case .fade: "Local files only. Crossfade takes priority over gapless playback."
    case .gapless:
      "Prepares adjacent local files and queues compatible streams ahead of time. Network and format changes can cause gaps."
    case .quality:
      "Applies to the next stream. Data saver prefers lower bitrate AAC when available."
    case .normalize: "Uses sampled local track levels and peak headroom."
    case .streamNormalize: "Gently balances quiet and loud passages in YouTube Music AAC streams."
    case .boost: "Adds up to 6 dB to AAC streams with soft peak limiting. Start at a low listening volume."
    case .levels: "YouTube Music before and after effects, in dBFS RMS, before the volume slider."
    case .eqDisabled: "Local files and compatible AAC streams. HLS bypasses processing. For AAC, choose streaming effects under Sound."
    case .language: "Applies to navigation and common controls. Some text remains in English."
    case .online:
      "Enabled providers receive track metadata for this song and up to two upcoming tracks. YouTube Music and Unison use the video ID. Better Lyrics and QQ can require service authorization."
    case .time: "Switch between remaining and elapsed time in the play bar."
    case .mini: "Keep a floating player above your other windows."
    case .editor: "Customize fonts, alignment and karaoke behaviour in the player."
    case .sound: "Remember the last volume on this Mac for this profile."
    default: ""
    }
  }
  var keywords: String {
    switch self {
    case .identity: "avatar picture guest likes playlists albums artists foto gambar nama profil"
    case .listens: "connections spotify playlists paste url link drop duplicate transfer history json csv import export match songs listenbrainz scrobble token server sambungan"
    case .remote: "connections stream deck scarrlett link phone telefon"
    case .presence: "connections discord rich presence buttons card privacy"
    case .sync: "login google sign in sign out merge conflict cloud log masuk akaun segerak"
    case .data: "history queue position resume backup export privacy sandaran privasi"
    case .style: "look theme tema gaya"
    case .startup: "startup mula permulaan"
    case .typography: "font size weight refresh rate quick text"
    case .companions: "language pronunciation fallback romanized translation size"
    case .trims: "offset trim word line sync"
    case .providers: "priority order provider "+LyricSource.allCases.map(\.title).joined(separator:" ")
    case .editor: "karaoke lirik"
    case .routing: "airpods stereo headphones mono audio output crossfeed speakers"
    case .effects: "pitch transpose speed bass boost reverb room"
    case .mini: "pill lyrics opacity extended snap"
    case .auto: "smart shuffle interval queue balanced resume double click lock screen lyrics artwork media controls control centre"
    case .sound: "volume logarithmic step fade pause"
    case .eq: "equaliser penyama bunyi preset bass treble preamp vocals"
    case .timing: "offset delay"
    default: ""
    }
  }
  static func matches(_ query: String) -> [Self] {
    allCases.filter { item in
      let strings = [item.page.rawValue,item.rawValue]
      let translated = ["ms","en"].flatMap { code -> [String] in
        guard let path=Bundle.main.path(forResource:code,ofType:"lproj"),let bundle=Bundle(path:path) else{return []}
        return strings.map{bundle.localizedString(forKey:$0,value:nil,table:nil)}
      }
      let index = (strings + translated + [item.detail,item.keywords]).joined(
        separator: " ")
      return query.split(separator: " ").allSatisfy {
        index.range(of:String($0),options:[.diacriticInsensitive,.caseInsensitive]) != nil
      }
    }
  }
}

extension View {
  @ViewBuilder fileprivate func settingsContent(isProfile: Bool) -> some View {
    if isProfile { self } else { self.padding(22).buttonStyle(CollectionButton()).settingsGlass() }
  }
  func settingsGlass(interactive: Bool = false) -> some View {
    modifier(SettingsGlass(interactive: interactive))
  }
}
private struct ListeningSwitch:View {
  let title:LocalizedStringKey
  @Binding var isOn:Bool
  init(_ title:LocalizedStringKey,isOn:Binding<Bool>) {self.title=title;_isOn=isOn}
  var body:some View {
    HStack(spacing:16) {
      Text(title).fixedSize(horizontal:false,vertical:true)
      Spacer(minLength:0)
      Toggle(title,isOn:$isOn).labelsHidden()
    }.frame(minHeight:28)
  }
}

private struct SettingsGlass: ViewModifier {
  let interactive: Bool
  @Environment(\.accessibilityReduceTransparency) var solid
  @Environment(\.colorSchemeContrast) var contrast
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
    if solid || contrast == .increased {
      content.foregroundStyle(.white).background(Color(rgb: 0x261e23), in: shape).overlay(
        shape.strokeBorder(.white.opacity(0.4)).allowsHitTesting(false))
    } else {
      content.foregroundStyle(.white)
        .background(
          LinearGradient(
            colors: [.white.opacity(0.055), .clear], startPoint: .topLeading,
            endPoint: .bottomTrailing), in: shape
        )
        .background(.black.opacity(0.10), in: shape)
        .glassEffect(.regular.interactive(interactive), in: shape)
        .overlay(
          shape.strokeBorder(
            LinearGradient(
              colors: [.white.opacity(0.35), .white.opacity(0.055), .white.opacity(0.19)],
              startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1
          ).allowsHitTesting(false))
    }
  }
}
private struct ProfilePortrait: View {
  let data: Data, name: String, accent: Int
  var body: some View {
    Group {
      if !data.isEmpty {
        ProfileAvatar(data: data, size: 78)
      } else {
        let letters = name.split(separator: " ").prefix(2).compactMap(\.first)
        Text(String(letters).uppercased()).font(
          .system(size: 32, weight: .semibold, design: .rounded)
        )
        .frame(width: 78, height: 78)
        .background(
          LinearGradient(
            colors: [Color(rgb: accent), Color(rgb: 0x440b1f)], startPoint: .topLeading,
            endPoint: .bottomTrailing), in: Circle())
      }
    }.padding(4).glassEffect(.regular, in: Circle()).overlay(
      Circle().strokeBorder(.white.opacity(0.4))
    )
    .accessibilityHidden(true)
  }
}

struct ProfileAvatar: View {
  let data: Data
  let size: CGFloat
  var body: some View {
    Group {
      if let image = NSImage(data: data) {
        Image(nsImage: image).resizable().scaledToFill()
      } else {
        Image(systemName: "person.crop.circle").resizable().scaledToFit().foregroundStyle(
          .secondary)
      }
    }.frame(width: size, height: size).clipShape(Circle()).accessibilityHidden(true)
  }
}

struct ProfileEditor: View {
  @State var name: String
  @State var photo: Data
  @AppStorage("profileAccent") private var accent = Palette.gold
  var synced = false
  var close:()->Void = {}
  var request = 0
  @State private var discard = false
  @State private var originalName:String?
  @State private var originalPhoto:Data?
  private func cancel() {
    if originalName != name || originalPhoto != photo {discard=true} else {close()}
  }
  let save: (String, Data) -> Void
  @State private var picking = false
  @State private var failed = false
  var body: some View {
    VStack(spacing: 16) {
      Text("Edit Profile").font(.title2.bold())
      ProfilePortrait(data: photo, name: name, accent: accent)
      HStack {
        Button(photo.isEmpty ? "Choose Photo…" : "Replace Photo…") { picking = true }
        if !photo.isEmpty { Button("Remove") { photo = Data() } }
      }
      if failed { Text("Choose a readable image under 25 MB.").foregroundStyle(Palette.champagne) }
      TextField("Display name", text: $name).onChange(of: name) { name = String(name.prefix(60)) }
      Text(synced ? "Save to your Scarrlett account and sync across Macs" : "Only on this Mac")
        .foregroundStyle(.secondary)
      HStack {
        Button("Cancel") { cancel() }.keyboardShortcut(.cancelAction)
        Button("Save") {
          save(name.trimmingCharacters(in: .whitespacesAndNewlines), photo)
          close()
        }.keyboardShortcut(.defaultAction)
      }
    }.buttonStyle(CollectionButton()).padding(24).frame(width: 350).settingsGlass()
      .padding(14).tint(Color(rgb: accent))
      .onAppear {originalName=name; originalPhoto=photo}
      .onChange(of:request) {cancel()}
      .confirmationDialog("Discard profile changes?",isPresented:$discard) {
        Button("Discard",role:.destructive){close()}
      }
      .preferredColorScheme(.dark)
      .fileImporter(isPresented: $picking, allowedContentTypes: [.image]) { result in
        guard case .success(let url) = result else { return }
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let data = Self.thumbnail(url) else {
          failed = true
          return
        }
        failed = false
        photo = data
      }
  }
  static func thumbnail(_ url: URL) -> Data? {
    guard let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size < 25_000_000,
      let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(
        source, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceThumbnailMaxPixelSize: 384,
          kCGImageSourceCreateThumbnailWithTransform: true,
        ] as CFDictionary)
    else { return nil }
    return NSBitmapImageRep(cgImage: image).representation(
      using: .jpeg, properties: [.compressionFactor: 0.85])
  }
}

private struct LoginPreference: View {
  @State private var status = SMAppService.mainApp.status
  @State private var problem = ""
  var body: some View {
    Toggle(
      "Launch at login",
      isOn: Binding(
        get: { status == .enabled || status == .requiresApproval },
        set: { enabled in
          do {
            if enabled {
              try SMAppService.mainApp.register()
            } else {
              try SMAppService.mainApp.unregister()
            }
            problem = ""
          } catch {
            problem = "Check Login Items in System Settings and run the app from Applications."
          }
          status = SMAppService.mainApp.status
        }))
    if !problem.isEmpty { Text(problem) }
    if status == .requiresApproval || !problem.isEmpty {
      Button("Open Login Items") { SMAppService.openSystemSettingsLoginItems() }
    }
  }
}

private struct ThemeEditor: View {
  @Binding var look: Look
  @Binding var brightness: Double
  @Binding var motion: Bool
  @Binding var accent: Int
  @AppStorage("customThemes") private var saved = Data()
  @State private var name = ""
  struct Theme: Codable { let style: String, brightness: Double, motion: Bool, accent: Int }
  private var themes: [String: Theme] {
    (try? JSONDecoder().decode([String: Theme].self, from: saved)) ?? [:]
  }
  var body: some View {
    ColorPicker(
      "Accent colour",
      selection: Binding(
        get: { Color(rgb: accent) },
        set: { color in
          guard let c = NSColor(color).usingColorSpace(.sRGB) else { return }
          accent =
            Int(c.redComponent * 255) * 65536 + Int(c.greenComponent * 255) * 256
            + Int(c.blueComponent * 255)
        }), supportsOpacity: false)
    HStack {
      TextField("Theme name", text: $name)
      Button("Save theme") {
        var map = themes
        map[name] = Theme(
          style: look.rawValue, brightness: brightness, motion: motion, accent: accent)
        saved = (try? JSONEncoder().encode(map)) ?? saved
        name = ""
      }.disabled(
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 40
          || themes[name] != nil)
    }
    ForEach(themes.keys.sorted(), id: \.self) { key in
      if let theme = themes[key] {
        HStack {
          Circle().fill(Color(rgb: theme.accent)).frame(width: 14)
          Button(key) {
            look = Look(rawValue: theme.style) ?? .original
            brightness = theme.brightness
            motion = theme.motion
            accent = theme.accent
          }
          Spacer()
          Button("Remove") {
            var map = themes
            map[key] = nil
            saved = (try? JSONEncoder().encode(map)) ?? saved
          }
        }
      }
    }
  }
}

private struct DownloadLibrary: View {
  let p: Player
  @AppStorage("offlineFolder") private var path = ""
  @State private var files = [URL]()
  @State private var message = ""
  private var folder: URL {
    path.isEmpty ? URL.downloadsDirectory.appending(path: "Scarrlett") : URL(fileURLWithPath: path)
  }
  private func refresh() {
    files =
      ((try? FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: .skipsHiddenFiles))
      ?? []).filter {
        (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
          && UTType(filenameExtension: $0.pathExtension)?.conforms(to: .audio) == true
      }.sorted {
        $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
      }
  }
  var body: some View {
    Text("Offline audio").font(.headline)
    Text(folder.path).textSelection(.enabled)
    Text("Manage audio you own or have permission to save. Streaming songs stay online.")
      .foregroundStyle(.secondary)
    HStack {
      Button("Choose folder…") {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url {
          path = url.path
          refresh()
        }
      }
      Button("Add files…") {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.audio]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let destination = folder
        let urls = panel.urls
        Task {
          let copied = await Task.detached {
            try? FileManager.default.createDirectory(
              at: destination, withIntermediateDirectories: true)
            return urls.filter { url in
              (try? FileManager.default.copyItem(
                at: url, to: destination.appending(path: url.lastPathComponent))) != nil
            }.count
          }.value
          message = "Copied \(copied) of \(urls.count). Existing files are kept."
          refresh()
        }
      }
      Button("Refresh") { refresh() }
    }
    if !message.isEmpty { Text(message) }
    Text(
      "\(files.count) files · "
        + ByteCountFormatter.string(
          fromByteCount: files.reduce(Int64(0)) {
            $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
          }, countStyle: .file))
    Group {
      ForEach(files, id: \.self) { url in
        HStack {
          Button(url.lastPathComponent) {
            p.tracks = [url]
            p.index = 0
            p.select("Local")
            p.control(.toggle)
          }.lineLimit(1)
          Spacer()
          Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
        }
      }
    }.onAppear { refresh() }
  }
}

private struct Maintenance: View {
  @State private var cacheSummary = ""
  private func refreshCache(){
    let root=URL.cachesDirectory.appending(path:"Scarrlett/Lyrics-v2")
    let files=((try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:[.fileSizeKey])) ?? []).filter {
      $0.pathExtension=="json" && $0.deletingPathExtension().lastPathComponent.count==64
    }
    let bytes=files.reduce(0){$0+((try? $1.resourceValues(forKeys:[.fileSizeKey]).fileSize) ?? 0)}
    cacheSummary="\(files.count) files · "+ByteCountFormatter.string(fromByteCount:Int64(bytes),countStyle:.file)
  }
  let p: Player
  @State private var note = ""
  @State private var confirm = false
  var body: some View {
    Text("Diagnostics").font(.headline)
    Text(
      "Scarrlett \(Updates.shared.version) (\(Updates.shared.build)) · \(ProcessInfo.processInfo.operatingSystemVersionString)"
    )
    Text(
      "Source · \(p.source)\nPending library edits · \(p.library.pending.count)\nLibrary · \(p.library.available ? "Available":"Unavailable")"
    ).textSelection(.enabled)
    DisclosureGroup("Lyric cache") {
      Text(cacheSummary).onAppear {refreshCache()}
    }
    Button("Export diagnostics…") {
      let dialog=NSSavePanel()
      dialog.nameFieldStringValue="Scarrlett-diagnostics.txt"
      dialog.allowedContentTypes=[.plainText]
      guard dialog.runModal() == .OK, let url=dialog.url else{return}
      let report="Scarrlett \(Updates.shared.version) (\(Updates.shared.build))\n\(ProcessInfo.processInfo.operatingSystemVersionString)\nPending edits: \(p.library.pending.count)\nLibrary available: \(p.library.available)\n"
      do {try report.write(to:url,atomically:true,encoding:.utf8);note="Diagnostics saved."}
      catch {note="Could not write diagnostics."}
    }
    Button("Clear cached lyrics…") { confirm = true }.confirmationDialog(
      "Clear downloaded lyric cache? Imported files and saved styles stay on this Mac.",
      isPresented: $confirm
    ) {
      Button("Clear cached lyrics", role: .destructive) {
        let root = URL.cachesDirectory.appending(path: "Scarrlett/Lyrics-v2")
        let files =
          (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil))
          ?? []
        var count = 0
        for file in files
        where file.pathExtension == "json"
          && file.deletingPathExtension().lastPathComponent.count == 64
        {
          if (try? FileManager.default.removeItem(at: file)) != nil { count += 1 }
        }
        refreshCache()
        note = "Cleared \(count) cached files."
      }
    }
    if !note.isEmpty { Text(note) }
  }
}

struct LyricSettings:View {
  let p:Player
  let item:SettingItem
  private var book:StyleBook {p.styles}
  private var style:LyricStyle {book.style}
  private var prefs:LyricPreferences {book.options}
  private var order:LyricOrder {prefs.sources}
  private func binding<T>(_ path:WritableKeyPath<LyricPreferences,T>)->Binding<T>{
    Binding(get:{book.options[keyPath:path]},set:{book.options[keyPath:path]=$0;book.commit()})
  }
  private func textBinding(_ path:WritableKeyPath<LyricStyle,String>)->Binding<String>{
    Binding(get:{style[keyPath:path]},set:{book.style[keyPath:path]=$0;book.commit()})
  }
  private func toggle(_ name:LocalizedStringKey,_ value:Binding<Bool>)->some View {
    HStack {Text(name);Spacer();Toggle(name,isOn:value).labelsHidden()}
  }
  private func step(_ name:LocalizedStringKey,_ value:Binding<Int>,_ range:ClosedRange<Int>,_ amount:Int=1,seconds:Bool=false)->some View {
    HStack {
      Text(name)
      Spacer()
      Button {value.wrappedValue=max(range.lowerBound,value.wrappedValue-amount)} label:{Image(systemName:"minus").frame(width:34,height:26).crystal()}
        .disabled(value.wrappedValue<=range.lowerBound).accessibilityLabel("Decrease").accessibilityHint(Text(name))
      Text(seconds ? String(format:"%+.1f s",Double(value.wrappedValue)/10):"\(value.wrappedValue)%")
        .monospacedDigit().frame(minWidth:60)
      Button {value.wrappedValue=min(range.upperBound,value.wrappedValue+amount)} label:{Image(systemName:"plus").frame(width:34,height:26).crystal()}
        .disabled(value.wrappedValue>=range.upperBound).accessibilityLabel("Increase").accessibilityHint(Text(name))
    }.buttonStyle(.plain)
  }
  private var codes:[String] {
    Set(LyricLanguage.codes).union(style.languages.keys).union(p.companionRows.map(\.language))
      .subtracting(["","und"]).sorted{language($0)<language($1)}
  }
  private func language(_ code:String)->String {
    code.isEmpty ? "None":Locale.current.localizedString(forLanguageCode:code) ?? code.uppercased()
  }
  private func exclusions(_ roman:Bool)->some View {
    let excluded=codes.filter{roman ? !style.roman($0):!style.translated($0)}
    return HStack {
      Text(roman ? "Don’t romanize" : "Don’t translate")
      Spacer()
      Menu {
        ForEach(codes,id:\.self) { code in
          Toggle(language(code),isOn:Binding(get:{excluded.contains(code)},set:{skip in
            var next=style
            next.show(roman:roman ? !skip:style.roman(code),translation:roman ? style.translated(code):!skip,language:code)
            book.style=next
            book.commit()
          }))
        }
      } label:{
        HStack {
          Text(excluded.isEmpty ? "None":excluded.map(language).joined(separator:", ")).lineLimit(1)
          Image(systemName:"chevron.up.chevron.down").font(.caption)
        }.padding(.horizontal,14).padding(.vertical,7).crystal()
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).frame(maxWidth:205,alignment:.trailing)
    }.disabled(roman ? !style.roman():!style.translated())
  }
  private func menuRow(_ title:LocalizedStringKey,_ selection:Binding<String>,_ choices:[String],label:@escaping(String)->String = {$0})->some View {
    HStack {
      Text(title)
      Spacer()
      Menu {
        Picker(title,selection:selection) {
          ForEach(choices,id:\.self){code in Text(label(code)).tag(code)}
        }.pickerStyle(.inline)
      } label:{
        HStack {
          Text(label(selection.wrappedValue)).lineLimit(1)
          Image(systemName:"chevron.up.chevron.down").font(.caption)
        }.padding(.horizontal,14).padding(.vertical,7).crystal()
      }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel(title)
    }
  }
  private func languageMenu(_ name:LocalizedStringKey,_ key:WritableKeyPath<LyricPreferences,String>,fallback:Bool=false)->some View {
    menuRow(name,binding(key),(fallback ? [""]:[])+codes,label:language)
  }
  private static let fonts=["System","Rounded","Serif","Mono"]+NSFontManager.shared.availableFontFamilies.sorted().filter{!["System","Rounded","Serif","Mono"].contains($0)}
  private var appearance:some View {
    VStack(alignment:.leading,spacing:14){
      HStack {
        Text("Lyrics style");Spacer()
        Menu(book.value.selected.isEmpty ? style.preset.rawValue:book.value.selected){
          ForEach(LyricStyle.Preset.allCases,id:\.self){ preset in
            Button(preset.rawValue){book.apply(preset);book.commit()}
          }
          Divider()
          ForEach(book.value.saved.keys.sorted(),id:\.self){name in
            Button(name){book.select(name);book.commit()}
          }
        }.frame(maxWidth:205)
      }
      step("Text size",Binding(get:{Int((style.size*100).rounded())},set:{book.style.size=Double($0)/100;book.commit()}),65...175,5)
      menuRow("Line weight",textBinding(\.weight),["Regular","Medium","Semibold","Bold","Heavy"])
      menuRow("Lyrics font",textBinding(\.face),Self.fonts)
      toggle("Quick line changes",binding(\.quick))
      toggle("Use display refresh rate",binding(\.refresh))
      Text("Higher rates use more power. Low Power Mode limits animation.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
      Button("Reset typography"){
        let base=LyricStyle.make(style.preset)
        book.style.size=base.size;book.style.face=base.face;book.style.weight=base.weight
        book.options.quick=false;book.options.refresh=false;book.commit()
      }
    }
  }
  private var languages:some View {
    VStack(alignment:.leading,spacing:14){
      Text("Translation and romanization").font(.headline)
      toggle("Romanization",Binding(get:{style.roman()},set:{enabled in
        var next=style;next.show(roman:enabled,translation:style.translated());book.style=next;book.commit()
      }))
      toggle("Romanized lyrics only",binding(\.romanOnly)).disabled(!style.roman())
      exclusions(true)
      Divider()
      toggle("Translation",Binding(get:{style.translated()},set:{enabled in
        var next=style;next.show(roman:style.roman(),translation:enabled);book.style=next;book.commit()
      }))
      Group {
        languageMenu("Translate into",\.target)
        languageMenu("Fallback language",\.fallback,fallback:true)
        exclusions(false)
        toggle("Translate missing lines on this Mac",binding(\.translateMissing))
        Text("Uses supplied translations first. Install language pairs in System Settings → General → Language & Region. Fallback applies when the song is already in your target language.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        if p.missingLanguage {Button("Retry on-device translation"){p.prepareCompanions()}}
      }.disabled(!style.translated())
      step("Translation size",binding(\.secondary),50...175,5)
      Text("Scales both translations and pronunciation. Language overrides are shared with the style editor.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
    }
  }
  private var timing:some View {
    VStack(alignment:.leading,spacing:14){
      Text("Lyrics timing").font(.headline)
      step("Timing offset",binding(\.shift),-150...150,seconds:true)
      step("Word-synced trim",binding(\.words),-50...50,seconds:true)
      step("Line-synced trim",binding(\.lines),-50...50,seconds:true)
      Text("Positive values show lyrics later. The matching trim is added to the global offset.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
      Button("Reset global timing"){
        book.options.shift=0;book.options.words=0;book.options.lines=0;book.commit()
      }
    }
  }
  private func source(_ source:LyricSource,_ index:Int)->some View {
    let available=p.online && (source.provider != "better" || p.betterLyrics) && (source.provider != "unison" || p.unison)
    let report = !order.enabled(source) ? "Off" : !available ? "Access off" :
      p.lyricReports[source.provider] ?? (p.findingLyrics ? "Checking…" : "")
    let detail = report.isEmpty || report==source.timing ? "" : " · "+report
    return HStack(spacing:10){
      Toggle(source.title,isOn:Binding(get:{order.enabled(source)},set:{on in
        var new=order
        if on {new.disabled.remove(source.rawValue)} else {new.disabled.insert(source.rawValue)}
        book.options.sources=new;book.commit()
      })).labelsHidden().accessibilityLabel(source.title+" · "+source.timing)
      VStack(alignment:.leading,spacing:3){
        Text(source.title).fontWeight(.semibold)
        Text(source.timing+detail).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
      }.opacity(order.enabled(source) ? 1:0.55)
      Spacer()
      ForEach([-1,1],id:\.self){ delta in
        Button {
          book.options.sources.move(source,delta);book.commit()
        } label:{Image(systemName:delta<0 ? "arrow.up":"arrow.down").frame(width:32,height:26).crystal()}
          .buttonStyle(.plain).disabled(!order.ordered.indices.contains(index+delta))
          .accessibilityLabel((delta<0 ? "Move up ":"Move down ")+source.title+" · "+source.timing)
      }
    }
  }
  var body:some View {
    switch item {
    case .typography: appearance
    case .companions: languages
    case .trims: timing
    default:
      VStack(alignment:.leading,spacing:12){
        Text("Lyrics sources").font(.headline)
        Text("Scarrlett checks enabled services directly. Higher rows win among exact matches. Imported lyrics and manual choices take priority.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        ForEach(Array(order.ordered.enumerated()),id:\.element){index,variant in
          if index>0 {Divider()}
          source(variant,index)
        }
        Button("Reset source priority"){book.options.sources=LyricOrder();book.commit()}.buttonStyle(CollectionButton())
      }
    }
  }
}

private struct StreamLevels:View {
  let p:Player
  private func db(_ energy:Float)->String {
    energy>0.00000001 ? String(format:"%.1f",10*log10(energy)):"−∞"
  }
  var body:some View {
    TimelineView(.periodic(from:.now,by:0.33)){_ in
      if !p.streaming || p.info==nil {
        Text("Play a YouTube Music song")
      } else if p.playingHLS {
        Text("Continuous audio · \(Int(p.secondsBuffered))s buffered · effects off").monospacedDigit()
      } else if let fx=p.processor,fx.frames.load(ordering:.relaxed)>0 {
        let before=fx.input.load(ordering:.relaxed)
        let after=fx.output.load(ordering:.relaxed)
        VStack(alignment:.leading,spacing:5) {
          Text("In \(db(before))   →   Out \(db(after))").monospacedDigit()
          Text("\(Int(max(0,p.time)))s played · \(Int(p.secondsBuffered))s buffered")
            .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
          if fx.sourceError.load(ordering:.relaxed) {
            Text("Audio source interrupted")
          } else if fx.zeroSeconds.load(ordering:.relaxed)>0.2 {
            Text("Silent input")
          }
        }
      } else {
        Text(p.playing ? "Effects unavailable for this stream":"Waiting for audio")
      }
    }.font(.callout)
  }
}

private struct DiscoveryPreferences:View {
  @Bindable var browser:Discovery
  var body:some View {
    Picker("Chart region",selection:$browser.region) {
      ForEach(["MY","SG","ID","TH","PH","IN","JP","KR","GB","US","AU","CA","DE","FR","BR"],id:\.self) { code in
        Text(Locale.current.localizedString(forRegionCode:code) ?? code).tag(code)
      }
    }.onChange(of:browser.region) {
      browser.malaysia=[]
      Task {await browser.charts()}
    }
    if !browser.hidden.isEmpty {
      Menu("Restore hidden recommendations (\(browser.hidden.count))") {
        ForEach(browser.hidden.sorted(),id:\.self) { key in
          Button(key){browser.hidden.remove(key)}
        }
      }
    }
  }
}

private struct TenBandPanel:View {
  let p:Player
  @State private var bands=[Int](repeating:0,count:10)
  @State private var name=""
  @State private var saved=[String:[Int]]()
  @AppStorage("allowPeakBoost") private var allow=false
  @AppStorage("preamp10") private var pre=0
  @State private var remember=false
  private var defaults:UserDefaults {p.library.defaults}
  @State private var renameFrom:String?
  private var cleanName:String {name.trimmingCharacters(in:.whitespacesAndNewlines)}
  private let presets:[String:[Int]]=[
    "Flat":[0,0,0,0,0,0,0,0,0,0],
    "Scarrlett Signature":[3,4,2,0,-1,0,2,1,1,2],
    "Bass Boost":[5,6,4,2,0,0,0,0,0,0],
    "Deep Bass":[7,5,2,0,-1,0,0,0,0,0],
    "Bass Reduction":[-6,-5,-4,-2,0,0,0,0,0,0],
    "Vocal Clarity":[-3,-2,-1,0,1,2,3,2,1,0],
    "Acoustic":[1,2,1,0,1,1,2,3,2,1],
    "R&B":[4,5,3,1,-1,1,2,1,2,2],
    "Hip-Hop":[5,6,4,1,0,1,2,0,2,3],
    "Pop":[1,2,1,0,1,2,3,2,1,1],
    "Rock":[3,3,1,-1,-2,0,2,3,3,2],
    "Jazz":[2,2,1,1,-1,0,1,2,2,3],
    "Classical":[1,1,0,0,0,0,1,1,2,2],
    "Electronic":[4,4,2,0,-2,-1,1,2,3,4],
    "Dance":[4,5,3,0,-1,0,1,2,3,2],
    "Treble Boost":[0,0,0,0,0,1,2,3,4,5],
    "Warm":[2,3,2,2,1,0,0,-1,-2,-2],
    "Night Listening":[-4,-3,-2,0,1,2,1,0,-2,-3],
    "Spoken Word":[-5,-4,-2,0,1,3,3,1,0,-2]]
  private func applyHeadroom(){
    // Start the ten-band path only when a legacy user edits the preamp.
    if ToneCurve(defaults,key:p.eqKey).bands.isEmpty {apply(bands)}
    else {p.applyEffects()}
  }
  func apply(_ values:[Int]){
    guard values.count==10 else{return}
    bands=values
    defaults.set(values,forKey:remember ? p.eqKey.map{"trackEQ."+$0} ?? "eq10":"eq10")
    p.applyEffects()
  }
  var body:some View {
    VStack(spacing:12){
      HStack {
        Menu(presets.first{$0.value==bands}?.key ?? "Custom"){
          ForEach(presets.keys.sorted(),id:\.self){key in Button(key){apply(presets[key]!)}}
          Divider()
          ForEach(saved.keys.sorted(),id:\.self){key in
            Menu(key){
              Button("Load"){if let curve=saved[key]{apply(curve);name=key;renameFrom=nil}}
              Button("Rename…"){renameFrom=key;name=key}
              Button("Delete",role:.destructive){if renameFrom==key {renameFrom=nil};saved[key]=nil;defaults.set(saved,forKey:"savedEQ")}
            }
          }
        }
        Button("Reset"){apply(Array(repeating:0,count:10));pre=0}
      }
      if let key=p.eqKey {
        ListeningSwitch("Remember bands for this song",isOn:Binding(get:{remember},set:{on in
          remember=on
          if on {apply(bands)} else {
            defaults.removeObject(forKey:"trackEQ."+key)
            loadBands()
            p.applyEffects()
          }
        }))
      }
      HStack(spacing:0) {
        ForEach(0..<10,id:\.self){i in
          let hz=["31","62","125","250","500","1k","2k","4k","8k","16k"][i]
          VStack(spacing:6){
            Button(String(bands[i])){bands[i]=0;apply(bands)}.buttonStyle(.plain).help("Reset band")
            Slider(value:Binding(get:{Double(bands[i])},set:{bands[i]=Int($0);apply(bands)}),in:-12...12,step:1)
              .frame(width:152).rotationEffect(.degrees(-90)).frame(width:22,height:154)
              .accessibilityLabel(hz+" Hz").accessibilityValue("\(bands[i]) dB")
              .onTapGesture(count:2){bands[i]=0;apply(bands)}
            Text(hz)
          }.frame(maxWidth:.infinity)
        }
      }.font(.caption.monospacedDigit())
      .background{
        Canvas {ctx,size in
          let mid=size.height/2
          var line=Path()
          line.move(to:CGPoint(x:0,y:mid));line.addLine(to:CGPoint(x:size.width,y:mid))
          ctx.stroke(line,with:.color(.white.opacity(0.15)),lineWidth:1)
          var path=Path()
          for i in bands.indices {
            let point=CGPoint(x:(Double(i)+0.5)*size.width/10,y:mid-Double(bands[i])*5.6)
            if i==0 {path.move(to:point)} else {path.addLine(to:point)}
          }
          ctx.stroke(path,with:.color(Color(rgb:p.accent)),lineWidth:2)
        }.allowsHitTesting(false)
      }
      Text("Frequency (Hz) · Gain −12 to +12 dB").font(.caption).foregroundStyle(.secondary)
      Stepper("Preamp · \(pre) dB",value:$pre,in:-12...12).onChange(of:pre){applyHeadroom()}
      ListeningSwitch("Prevent clipping",isOn:Binding(get:{!allow},set:{allow = !$0})).onChange(of:allow){applyHeadroom()}
      Text("Headroom reduces preamp gain when bands are boosted. Click a dB value to reset it.").font(.caption).foregroundStyle(.secondary)
      HStack{
        TextField("Custom preset name",text:$name)
        if let old=renameFrom {
          Button("Rename"){
            guard let curve=saved[old] else{return}
            saved[cleanName]=curve
            saved.removeValue(forKey:old)
            defaults.set(saved,forKey:"savedEQ")
            renameFrom=nil
          }.disabled(cleanName.isEmpty || saved[cleanName] != nil || presets[cleanName] != nil)
          Button("Cancel"){renameFrom=nil;name=""}
        } else {
          Button(saved[cleanName]==nil ? "Save":"Update"){
            saved[cleanName]=bands
            defaults.set(saved,forKey:"savedEQ")
          }.disabled(cleanName.isEmpty || presets[cleanName] != nil)
        }
      }
    }.onAppear{loadBands()}
  }
  private func loadBands(){
      remember=p.eqKey.map{defaults.object(forKey:"trackEQ."+$0) != nil} ?? false
      let curve=ToneCurve(defaults,key:p.eqKey)
      if curve.bands.isEmpty {
        bands=["bass","bass","bass","mid","mid","mid","mid","treble","treble","treble"].map{min(12,max(-12,defaults.integer(forKey:$0)))}
      } else {bands=curve.bands}
      saved=defaults.dictionary(forKey:"savedEQ") as? [String:[Int]] ?? [:]
  }
}

struct ListeningEffectsPanel:View {
  @Bindable var p:Player
  var body:some View {
    VStack(alignment:.leading,spacing:12) {
      HStack{
        Text("Speed and effects").font(.headline)
        Spacer()
        Button("Reset"){p.fx=ListeningFX()}
      }
      Slider(value:$p.fx.speed,in:0.5...2,step:0.05){Text("Speed · "+String(format:"%.2f×",p.fx.speed))}
      ListeningSwitch("Keep pitch",isOn:$p.fx.keepPitch)
      if p.soundspace.active {Text("Shared listening keeps the original speed.").font(.caption)}
      Group {
        Stepper("Transpose · \(p.fx.transpose) semitones",value:$p.fx.transpose,in:-12...12)
        Slider(value:$p.fx.bass,in:0...100){Text("Bass · \(Int(p.fx.bass))%")}
        Slider(value:$p.fx.reverb,in:0...100){Text("Reverb · \(Int(p.fx.reverb))%")}
        Picker("Space",selection:$p.fx.room){
          ForEach(["Studio","Room","Hall","Cathedral"],id:\.self){Text($0)}
        }
      }.disabled(p.streaming)
      Text("Transpose, bass and reverb apply to local files. Unsaved effects reset on launch.").font(.caption).foregroundStyle(.secondary)
      ListeningSwitch("Remember effects for this song",isOn:Binding(get:{p.rememberingFX},set:{p.rememberFX($0)})).disabled(p.eqKey==nil)
    }.disabled(p.soundspace.active || (p.source=="Local" && p.audio != nil && !(p.audio is LocalDeck)))
  }
}
