import SwiftUI

struct AccountPanel: View {
  @Bindable var accounts: Accounts
  @State private var globalConfirm = false
  @State private var google: Bool?
  @State private var offline = false
  @State private var history = false
  @State private var resume = false
  private var p: Player { accounts.player }
  private var db: CollectionStore { accounts.store }
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openWindow) private var openWindow
  @State private var retry = 0
  @State private var editing = false
  private var query: String {
    get { accounts.settingsQuery }
    nonmutating set { accounts.settingsQuery = newValue }
  }
  @State private var selection = 0
  @State private var submit = 0
  @FocusState private var searching: Bool
  @FocusState private var focused: String?
  @AppStorage("profile.name") private var name = ""
  @AppStorage("profile.photo") private var photo = Data()
  @AppStorage("look") private var look = Look.original
  @AppStorage("motion") private var motion = true
  @AppStorage("brightness") private var brightness = 0.78
  @AppStorage("lyricsVisible") private var visible = true
  @AppStorage("showRemaining") private var remaining = false
  private var account: some View {
    VStack(alignment: .leading, spacing: 14) {
      if let session = accounts.session {
        Text(session.user.email ?? "Scarrlett library").font(.headline)
        if accounts.busy {
          Text("Syncing…")
        } else if !db.pending.isEmpty {
          Text("\(db.pending.count) changes waiting to sync").foregroundStyle(.secondary)
        } else if let last = accounts.lastSync, accounts.note.isEmpty, db.conflicts.isEmpty {
          Text("Synced " + last.formatted()).foregroundStyle(.secondary)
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
      } else {
        Text("Take your library to another Mac").font(.headline)
        Text(
          "Save likes, personal playlists, albums, artists and lyric styles to a private Scarrlett account. Your local audio and lyric files stay on this Mac."
        ).fixedSize(horizontal: false, vertical: true)
        if google == true && !offline { Button("Continue with Google") { accounts.signIn() } }
        if offline {
          Button("Retry sign-in check") { retry += 1 }.foregroundStyle(.secondary)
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
      if !db.issue.isEmpty { Text(db.issue).foregroundStyle(.pink) }
    }.buttonStyle(CollectionButton()).disabled(accounts.busy)
      .task(id: retry) {
        if accounts.session == nil {
          offline = false
          google = nil
          do { google = try await Cloud.googleEnabled() } catch { offline = true }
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
    if accounts.busy { return "Syncing…" }
    if !db.conflicts.isEmpty { return "Review conflicting edits" }
    if !accounts.note.isEmpty { return accounts.note }
    if !db.pending.isEmpty { return "\(db.pending.count) changes waiting to sync" }
    if let last = accounts.lastSync {
      return "Synced " + last.formatted(.relative(presentation: .named))
    }
    return "Waiting for first sync"
  }

  private func returnToPlayer() {
    dismiss()
    openWindow(id: "player")
  }

  private var profile: some View {
    VStack(alignment: .leading, spacing: 20) {
      HStack(spacing: 18) {
        ProfileAvatar(data: photo, size: 72)
        VStack(alignment: .leading, spacing: 5) {
          Text(name.isEmpty ? (accounts.session == nil ? "Guest" : "Listener") : name).font(
            .title.bold()
          ).lineLimit(2)
          if let email = accounts.session?.user.email {
            Text(email).foregroundStyle(.secondary).textSelection(.enabled)
          }
          Button {
            accounts.settingsPage = .account
          } label: {
            Label(status, systemImage: "chevron.right.circle")
          }
          .buttonStyle(.link)
        }
      }
      HStack {
        Button("Edit Profile") { editing = true }
        Button(accounts.session == nil ? "Sign-in options" : "Account & Sync") {
          accounts.settingsPage = .account
        }
      }.buttonStyle(CollectionButton())
      if accounts.session == nil {
        Text(
          "Sign in to sync your likes, playlists and lyric styles between Macs. You can keep listening as a guest."
        ).foregroundStyle(.secondary)
      }
      Divider()
      Text("Your library").font(.headline)
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 104))], spacing: 12) {
        ForEach(LibrarySection.allCases, id: \.self) { section in
          Button {
            p.browser.showLibrary(section)
            returnToPlayer()
          } label: {
            VStack(spacing: 6) {
              Image(systemName: section.symbol).foregroundStyle(Color.pink)
              Text(String(section.profileCount(p))).font(.title2.bold().monospacedDigit())
              Text(section.rawValue).font(.callout)
            }.frame(maxWidth: .infinity).padding(.vertical, 14).background(
              .white.opacity(0.05), in: .rect(cornerRadius: 14))
          }.buttonStyle(.plain)
        }
      }
    }.sheet(isPresented: $editing) {
      ProfileEditor(name: name, photo: photo) { newName, newPhoto in
        name = newName
        photo = newPhoto
      }
    }
  }

  private func settingSwitch(_ item: SettingItem, _ value: Binding<Bool>) -> some View {
    HStack {
      Text(item.rawValue).fixedSize(horizontal: false, vertical: true)
      Spacer()
      Toggle(item.rawValue, isOn: value).labelsHidden()
    }
  }

  @ViewBuilder private func control(_ item: SettingItem) -> some View {
    @Bindable var player = p
    switch item {
    case .identity: profile
    case .sync: account
    case .data: privacy
    case .updates:
      Button("Check for Updates…") {
        returnToPlayer()
        Updates.shared.check(manual: true)
      }
    case .keys:
      ForEach(
        [
          "Settings   ⌘,", "Search music   ⌘K", "Open audio or playlist   ⌘O", "Mini player   ⇧⌘M",
          "Search settings   /",
        ], id: \.self
      ) { Text($0) }
    case .style:
      Picker("Style", selection: $look) {
        ForEach(Look.allCases, id: \.self) { Text($0 == .soft ? "Soft" : $0.rawValue) }
      }
    case .light: Slider(value: $brightness, in: 0.3...1) { Text("Brightness") }
    case .waves: settingSwitch(item, $motion)
    case .mini: Button("Open Mini Player") { openWindow(id: "mini") }
    case .time: settingSwitch(item, $remaining)
    case .sound:
      Slider(
        value: Binding(get: { Double(p.volume) }, set: { p.control(.volume(Int($0.rounded()))) }),
        in: 0...100
      ) { Text("Volume · \(p.volume)%") }.disabled(p.info == nil)
    case .lyrics: settingSwitch(item, $visible)
    case .editor:
      Button("Edit lyric style…") {
        returnToPlayer()
        accounts.editFromSettings = true
      }
    case .online: settingSwitch(item, $player.online)
    case .unison: settingSwitch(item, $player.unison).disabled(!p.online)
    case .better: settingSwitch(item, $player.betterLyrics).disabled(!p.online)
    case .local: settingSwitch(item, $player.localLyrics)
    case .timing:
      if p.info != nil {
        Stepper(
          "Timing  \(p.offset,specifier:"%+.1f") s", onIncrement: { p.adjust(p.offset + 0.1) },
          onDecrement: { p.adjust(p.offset - 0.1) })
        Button("Reset timing") { p.adjust(0) }
      } else {
        Text("Play a song to adjust lyric timing.")
      }
    }
  }

  private var results: [SettingItem] { SettingItem.matches(query) }
  private func select(_ item: SettingItem, _ proxy: ScrollViewProxy) {
    accounts.settingsPage = item.page
    query = ""
    searching = false
    Task { @MainActor in
      await Task.yield()
      proxy.scrollTo(item, anchor: .center)
      focused = item.rawValue
    }
  }

  private var sidebar: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 5) {
        navigationGroups
      }.padding(14)
    }.frame(width: 220).background(.white.opacity(0.035))
  }
  @ViewBuilder private var navigationGroups: some View {
    ForEach(["Personal", "App", "Look", "Listening"], id: \.self) { group in
      Text(group).font(.subheadline.bold()).foregroundStyle(.secondary).padding(.leading, 10)
        .padding(.top, 14)
      ForEach(SettingsPage.allCases.filter { $0.group == group }, id: \.self) { page in
        let active = accounts.settingsPage == page && query.isEmpty
        Button {
          query = ""
          searching = false
          accounts.settingsPage = page
        } label: {
          Label {
            Text(page.rawValue).fontWeight(.medium)
          } icon: {
            Image(systemName: page.icon).foregroundStyle(active ? Color.pink : .secondary)
          }
          .frame(maxWidth: .infinity, alignment: .leading).padding(10)
          .background(.white.opacity(active ? 0.10 : 0), in: .rect(cornerRadius: 10))
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
      }
    }
  }

  var body: some View {
    GeometryReader { geo in
      let compact = geo.size.width < 730
      VStack(spacing: 0) {
        HStack(spacing: 16) {
          TextField("Search settings", text: $accounts.settingsQuery).textFieldStyle(.roundedBorder)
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
          if compact {
            Picker("Section", selection: $accounts.settingsPage) {
              ForEach(SettingsPage.allCases, id: \.self) { Text($0.rawValue) }
            }.labelsHidden().onChange(of: accounts.settingsPage) { query = "" }
          } else {
            Text("Settings").foregroundStyle(.secondary)
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            Text(query.isEmpty ? accounts.settingsPage.rawValue : "Search").bold()
          }
          Spacer()
          Button("Close", systemImage: "xmark") { dismiss() }.labelStyle(.iconOnly).buttonStyle(
            .plain)
        }.padding(13)
        Divider()
        HStack(spacing: 0) {
          if !compact {
            sidebar
            Divider()
          }
          ScrollViewReader { proxy in
            ScrollView {
              VStack(alignment: .leading, spacing: 16) {
                if query.isEmpty {
                  Text(accounts.settingsPage.rawValue).font(.title.bold()).id("heading")
                  VStack(alignment: .leading, spacing: 16) {
                    ForEach(accounts.settingsPage.items, id: \.self) { item in
                      if item != accounts.settingsPage.items.first { Divider() }
                      VStack(alignment: .leading, spacing: 8) {
                        control(item)
                        if !item.detail.isEmpty {
                          Text(item.detail).font(.callout).foregroundStyle(.secondary).fixedSize(
                            horizontal: false, vertical: true)
                        }
                      }.frame(maxWidth: .infinity, alignment: .leading).id(item)
                        .focusable().focused($focused, equals: item.rawValue)
                    }
                  }.padding(20).background(.white.opacity(0.06), in: .rect(cornerRadius: 18))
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
                        Text(item.rawValue).bold()
                        Text(item.page.rawValue).foregroundStyle(.secondary)
                      }
                      .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                      .background(
                        .white.opacity(index == selection ? 0.12 : 0.04),
                        in: .rect(cornerRadius: 12))
                    }.buttonStyle(.plain).id(index)
                  }
                }
              }.frame(maxWidth: 720, alignment: .leading).padding(compact ? 16 : 32).frame(
                maxWidth: .infinity)
            }.onChange(of: selection) { proxy.scrollTo(selection) }
              .onChange(of: accounts.settingsPage) { proxy.scrollTo("heading", anchor: .top) }
              .onChange(of: submit) {
                if !query.isEmpty, results.indices.contains(selection) {
                  select(results[selection], proxy)
                }
              }
          }
        }
      }
    }.toggleStyle(.switch).fontDesign(.rounded).tint(.pink)
      .background(Color(rgb: 0x191619)).preferredColorScheme(.dark)
      .onDisappear { query = "" }
      .onKeyPress("/") {
        if searching { return .ignored }
        searching = true
        return .handled
      }
      .onExitCommand {
        if !query.isEmpty { query = "" } else if searching { searching = false } else { dismiss() }
      }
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
  case privacy = "Privacy & Data"
  case general = "General"
  case shortcuts = "Keyboard Shortcuts"
  case appearance = "Appearance"
  case mini = "Mini Player"
  case playback = "Playback"
  case sound = "Sound"
  case lyrics = "Lyrics"
  var group: String {
    switch self {
    case .profile, .account, .privacy: "Personal"
    case .general, .shortcuts: "App"
    case .appearance, .mini: "Look"
    default: "Listening"
    }
  }
  var icon: String {
    switch self {
    case .profile: "person.crop.circle"
    case .account: "icloud"
    case .privacy: "lock.shield"
    case .general: "gearshape"
    case .shortcuts: "keyboard"
    case .appearance: "paintpalette"
    case .mini: "pip"
    case .playback: "play"
    case .sound: "speaker.wave.2"
    case .lyrics: "music.mic"
    }
  }
  var items: [SettingItem] {
    switch self {
    case .profile: [.identity]
    case .account: [.sync]
    case .privacy: [.data]
    case .general: [.updates]
    case .shortcuts: [.keys]
    case .appearance: [.style, .light, .waves]
    case .mini: [.mini]
    case .playback: [.time]
    case .sound: [.sound]
    case .lyrics: [.lyrics, .editor, .online, .unison, .better, .local, .timing]
    }
  }
}

enum SettingItem: String, CaseIterable {
  case identity = "Name, photo and library"
  case sync = "Sign-in and library sync"
  case data = "Sync preferences and export"
  case updates = "Check for updates"
  case keys = "Keyboard shortcuts"
  case style = "Style"
  case light = "Brightness"
  case waves = "Animate waves and album colours"
  case mini = "Mini player"
  case time = "Show remaining time"
  case sound = "Volume"
  case lyrics = "Show lyrics"
  case editor = "Lyric style"
  case online = "YouTube Music and LRCLIB"
  case unison = "Also search Unison"
  case better = "Better Lyrics"
  case local = "Local ytm-rs lyrics"
  case timing = "Timing"
  var page: SettingsPage { SettingsPage.allCases.first { $0.items.contains(self) }! }
  var detail: String {
    switch self {
    case .online:
      "Online services receive song details for this track and upcoming songs. Unison also receives the video ID."
    case .time: "Switch between remaining and elapsed time in the play bar."
    case .mini: "Keep a floating player above your other windows."
    case .local: "Read matching lyrics on this Mac without uploading files."
    case .editor: "Customize fonts, alignment and karaoke behaviour in the player."
    case .sound: "Adjust the current source’s playback volume."
    default: ""
    }
  }
  var keywords: String {
    switch self {
    case .identity: "avatar picture guest likes playlists albums artists"
    case .sync: "google sign in sign out merge conflict cloud"
    case .data: "history queue position resume backup export privacy"
    case .style: "look theme"
    case .timing: "offset delay"
    default: ""
    }
  }
  static func matches(_ query: String) -> [Self] {
    allCases.filter { item in
      let index = [item.page.rawValue, item.rawValue, item.detail, item.keywords].joined(
        separator: " ")
      return query.split(separator: " ").allSatisfy {
        index.localizedCaseInsensitiveContains(String($0))
      }
    }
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
  let save: (String, Data) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var picking = false
  @State private var failed = false
  var body: some View {
    VStack(spacing: 16) {
      Text("Edit Profile").font(.title2.bold())
      ProfileAvatar(data: photo, size: 100)
      HStack {
        Button(photo.isEmpty ? "Choose Photo…" : "Replace Photo…") { picking = true }
        if !photo.isEmpty { Button("Remove") { photo = Data() } }
      }
      if failed { Text("Choose a readable image under 25 MB.").foregroundStyle(.pink) }
      TextField("Display name", text: $name).onChange(of: name) { name = String(name.prefix(60)) }
      Text("Only on this Mac").foregroundStyle(.secondary)
      HStack {
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Save") {
          save(name.trimmingCharacters(in: .whitespacesAndNewlines), photo)
          dismiss()
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(28).frame(width: 350)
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
