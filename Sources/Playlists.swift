import SwiftUI
import UniformTypeIdentifiers

// Match the player's compact, high-contrast controls on every sheet.
struct CollectionButton:ButtonStyle {
  @Environment(\.isEnabled) private var enabled
  func makeBody(configuration:Configuration)->some View {
    configuration.label.font(.system(size:12,weight:.medium,design:.rounded))
      .lineLimit(1).foregroundStyle(.white).padding(.horizontal,11).padding(.vertical,6)
      .contentShape(Capsule()).crystal()
      .opacity(enabled ? (configuration.isPressed ? 0.62:1):0.45)
  }
}

struct PlaylistAction:View {
  let player:Player
  let track:LikedTrack
  var body:some View {
    if let record=SavedRecording(track) {
      Button("Add to Playlist…",systemImage:"text.badge.plus"){player.addSelection=[record]}
    }
  }
}
struct PinAction:View {
  let player:Player
  let card:MusicCard
  var body:some View {
    if card.kind != .song {
      let saved=player.library.rows["pin."+card.id]?.value != nil
      Button(saved ? "Remove from Library":"Save to Library",systemImage:saved ? "bookmark.fill":"bookmark"){player.library.toggle(card)}
    }
  }
}

struct MixArt:View {
  let store:CollectionStore
  let mix:Mix
  let size:CGFloat
  var body:some View {
    let entries=store.entries(mix.id)
    let chosen=entries.first{$0.id==mix.cover} ?? entries.first
    if entries.count>=4 && mix.cover==nil {
      Grid(horizontalSpacing:0,verticalSpacing:0) {
        ForEach(0..<2,id:\.self) {row in
          GridRow {
            ForEach(0..<2,id:\.self) {col in
              CoverThumb(path:entries[row*2+col].recording.art,size:size/2)
            }
          }
        }
      }.clipShape(.rect(cornerRadius:9))
    } else {CoverThumb(path:chosen?.recording.art,size:size)}
  }
}
struct AddToMix:View {
  let p:Player
  let songs:[SavedRecording]
  var onCreated: ((Mix) -> Void)? = nil
  @State private var query=""
  @State private var name=""
  @State private var selected:UUID?
  @Environment(\.dismiss) private var dismiss
  var body:some View {
    let create=selected==nil
    let clean=name.trimmingCharacters(in:.whitespacesAndNewlines)
    VStack(alignment:.leading,spacing:15) {
      Text(songs.isEmpty ? "New Playlist":"Add to Playlist").font(.title2.bold())
      if !songs.isEmpty {
        Text("\(songs.count) "+(songs.count==1 ? "song":"songs")).foregroundStyle(.secondary)
        if !p.library.mixes.isEmpty {
          TextField("Find a playlist",text:$query).textFieldStyle(.roundedBorder)
          ScrollView {
            LazyVStack {
              ForEach(p.library.mixes.filter{query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)}){ mix in
                Button {selected=mix.id} label:{
                  HStack {MixArt(store:p.library,mix:mix,size:34);Text(mix.name).lineLimit(1);Spacer()
                    if selected==mix.id {Image(systemName:"checkmark").foregroundStyle(Palette.champagne)}
                  }.padding(6).contentShape(Rectangle())
                }.buttonStyle(.plain)
              }
            }
          }.frame(maxHeight:180)
        }
      }
      TextField("New playlist name",text:$name).textFieldStyle(.roundedBorder)
        .onChange(of:name) {selected=nil}
      if !p.library.issue.isEmpty {Text(p.library.issue).foregroundStyle(Palette.champagne)}
      HStack {
        Spacer()
        Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction)
        Button("Done") {
          if let selected,!p.library.mixes.contains(where:{$0.id==selected}) {self.selected=nil;return}
          let mix=p.library.mixes.first{$0.id==selected} ?? Mix(name:clean)
          if p.library.append(songs,to:mix,new:create) {
            dismiss()
            if create { onCreated?(mix) }
          }
        }.keyboardShortcut(.defaultAction).disabled(create && (clean.isEmpty || clean.count>160))
      }.buttonStyle(CollectionButton())
    }.padding(24).frame(width:380).preferredColorScheme(.dark)
  }
}

struct LibraryBackup:Codable {
  var version=1
  var items:[LibraryValue]
  static func csv(_ s:String)->String {
    let safe=s.trimmingCharacters(in:.whitespacesAndNewlines)
    let prefix=safe.first.map{"=+-@".contains($0)}==true ? "'":""
    return "\""+prefix+safe.replacingOccurrences(of:"\"",with:"\"\"")+"\""
  }
  @MainActor static func save(_ store:CollectionStore,mix:Mix?=nil) {
    let panel=NSSavePanel()
    panel.allowedContentTypes=mix==nil ? [.json]:[.commaSeparatedText]
    panel.nameFieldStringValue=mix.map{$0.name+".csv"} ?? "Scarrlett Library.json"
    guard panel.runModal() == .OK,let url=panel.url else{return}
    do {
      if let mix {
        let lines=store.entries(mix.id).map {e in [e.recording.song.title,e.recording.song.artist,e.recording.song.album,e.recording.video].map(csv).joined(separator:",")}
        try ("Title,Artist,Album,Video ID\r\n"+lines.joined(separator:"\r\n")).write(to:url,atomically:true,encoding:.utf8)
      } else {try JSONEncoder().encode(Self(items:store.transferable)).write(to:url,options:.atomic)}
    } catch {store.issue="Couldn’t write the export."}
  }
  @MainActor static func read(_ p:Player) {
    let panel=NSOpenPanel();panel.allowedContentTypes=[.json]
    guard panel.runModal() == .OK,let url=panel.url else{return}
    do {
      guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? Int.max)<32_000_000 else{throw StoreFailure.invalid}
      let backup=try JSONDecoder().decode(Self.self,from:Data(contentsOf:url))
      guard backup.version==1,backup.items.allSatisfy({$0.valid}),Set(backup.items.map(\.key)).count==backup.items.count else{throw StoreFailure.invalid}
      let list=backup.items.filter{switch $0 {case .history,.resume:return false;default:return true}}
      let ask=NSAlert();ask.messageText="Merge this library?"
      ask.informativeText="Add \(list.filter{p.library.rows[$0.key]==nil}.count) new items. Existing edits and removals are kept."
      ask.addButton(withTitle:"Merge");ask.addButton(withTitle:"Cancel")
      if ask.runModal() == .alertFirstButtonReturn,p.library.merge(list){p.restoreLibrary()}
    } catch {p.library.issue="Couldn’t read this Scarrlett backup."}
  }
}

struct MyLibrary: View {
  let p: Player
  private var store: CollectionStore { p.library }
  private var section: LibrarySection { p.browser.librarySection }
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var search = ""
  @State private var filter = ""
  @State private var name = ""
  @State private var rename = false
  @State private var create = false
  @State private var undo = [LibraryValue]()
  @State private var picked = Set<UUID>()
  @State private var choosing = false

  private var pins: [Pin] {
    guard let kind = section.pinKind else { return [] }
    return store.pins.filter { $0.type == kind.rawValue }
  }

  private var count: Int {
    switch section {
    case .liked: p.likes.items.count
    case .playlists: store.mixes.count
    default: pins.count
    }
  }

  private func show(_ destination: LibrarySection) {
    withAnimation(reduced ? nil : .easeOut(duration: 0.16)) {
      p.browser.showLibrary(destination)
    }
  }

  private func play(_ list: [MixEntry], _ start: MixEntry? = nil, shuffle: Bool = false) {
    let tracks = list.map(\.track)
    guard let first = start?.track ?? (shuffle ? tracks.randomElement() : tracks.first) else { return }
    let full = shuffle ? [first] + tracks.filter { $0.queueID != first.queueID } : tracks
    p.startCollection(full, at: first)
    p.control(.shuffle(shuffle))
  }

  @discardableResult private func remove(_ values: [LibraryValue]) -> Bool {
    guard store.edit([], remove: values.map(\.key)) else { return false }
    undo = values
    return true
  }

  var body: some View {
    let current = p.browser.playlistID.flatMap { id in store.mixes.first { $0.id == id } }
    GeometryReader { proxy in
      let compact = proxy.size.width < 610
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 10) {
          Button("Back", systemImage: "chevron.left") { p.browser.back() }
            .labelStyle(.iconOnly).buttonStyle(CollectionButton()).help("Back")
          if let current { MixArt(store: store, mix: current, size: 36) }
          Text(current?.name ?? "Library").font(.system(size: 23, weight: .bold, design: .rounded))
            .lineLimit(1).help(current?.name ?? "Library")
          Spacer(minLength: 0)
          if !undo.isEmpty {
            Button("Undo") { if store.edit(undo) { undo = [] } }
              .buttonStyle(CollectionButton()).help("Undo last removal")
          }
          if current == nil {
            if !compact { searchField }
            Button { create = true } label: {
              if compact { Image(systemName: "plus") }
              else { Label("New Playlist", systemImage: "plus") }
            }.buttonStyle(CollectionButton()).accessibilityLabel("New Playlist").help("New Playlist")
            Menu {
              Button("Export Library…") { LibraryBackup.save(store) }
              Button("Import Backup…") { LibraryBackup.read(p) }
            } label: { Image(systemName: "ellipsis") }
              .menuIndicator(.hidden).fixedSize().buttonStyle(.glass)
              .accessibilityLabel("Library backup").help("Library backup")
          }
        }
        if let current {
          detail(current, compact: compact)
        } else {
          HStack(spacing: 8) {
            sectionPicker
            if compact { Spacer(minLength: 0); searchField }
          }
          Divider()
          if section == .liked {
            LikedSongs(p: p, query: search, compact: compact)
          } else {
            browse.id(section)
          }
        }
        if !store.issue.isEmpty { Text(store.issue).font(.callout).foregroundStyle(Palette.champagne) }
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    .frame(maxWidth: 1080).padding(.top, 10)
    .onChange(of: section) { search = "" }
    .onChange(of: p.browser.playlistID) {
      filter = ""
      picked.removeAll()
      choosing = false
      rename = false
    }
    .onChange(of: current?.id) {
      // A playlist may disappear during sync, including while this tab is hidden.
      if current == nil, p.browser.playlistID != nil { p.browser.closePlaylist() }
    }
    .sheet(isPresented: $create) {
      AddToMix(p: p, songs: []) { mix in
        search = ""
        p.browser.showLibrary(.playlists, playlist: mix.id)
      }
    }
    .alert("Rename playlist", isPresented: $rename) {
      TextField("Playlist name", text: $name)
      Button("Cancel", role: .cancel) {}
      Button("Save") {
        if var m = current {
          m.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
          store.edit([.mix(m)])
        }
      }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 160)
    }
  }

  private var searchField: some View {
    HStack(spacing: 6) {
      Image(systemName: "magnifyingglass")
      TextField("Search", text: $search).textFieldStyle(.plain)
        .accessibilityLabel("Search " + section.rawValue)
      if !search.isEmpty {
        Button("Clear", systemImage: "xmark.circle.fill") { search = "" }
          .buttonStyle(.plain).labelStyle(.iconOnly)
      }
    }.frame(minWidth: 64, maxWidth: 215).padding(.horizontal, 12).padding(.vertical, 8).crystal()
  }

  private func sectionLabel(_ item: LibrarySection) -> some View {
    HStack(spacing: 6) {
      Image(systemName: item.symbol).foregroundStyle(section == item ? Palette.champagne : .white.opacity(0.8))
      Text(item.rawValue)
      if section == item {
        Text("\(count)").monospacedDigit().foregroundStyle(.secondary).font(.caption.bold())
      }
    }.font(.system(size: 13, weight: .semibold)).lineLimit(1)
  }

  private var sectionPicker: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 4) {
        ForEach(LibrarySection.allCases, id: \.self) { item in
          Button { show(item) } label: {
            sectionLabel(item).padding(.horizontal, 11).padding(.vertical, 7)
              .background(.white.opacity(section == item ? 0.2 : 0.06), in: Capsule())
              .contentShape(Capsule())
          }.buttonStyle(.plain).accessibilityLabel(item.rawValue)
            .accessibilityAddTraits(section == item ? .isSelected : [])
        }
      }.fixedSize()
      Menu {
        ForEach(LibrarySection.allCases, id: \.self) { item in
          Button(item.rawValue, systemImage: section == item ? "checkmark" : item.symbol) { show(item) }
        }
      } label: { sectionLabel(section) }
        .fixedSize().buttonStyle(.glass).help("Switch library section")
    }
  }

  @ViewBuilder private var browse: some View {
    let playlists = section == .playlists
    let mixes = playlists ? store.mixes.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) } : []
    let saved = pins.filter { search.isEmpty || ($0.title + " " + $0.subtitle).localizedCaseInsensitiveContains(search) }
    if mixes.isEmpty && saved.isEmpty {
      let empty = playlists ? "No playlists yet" : "No saved " + (section == .saved ? "playlists" : section.rawValue.lowercased()) + " yet"
      let hint = playlists ? "Choose New Playlist or add a song from its menu." : "Choose Save to Library from a collection’s menu."
      ContentUnavailableView(search.isEmpty ? empty : "No matches",
        systemImage: search.isEmpty ? section.symbol : "magnifyingglass",
        description: Text(search.isEmpty ? hint : "Try a different search."))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      ScrollView {
        LazyVStack(spacing: 6) {
          ForEach(mixes) { mix in
            Button { p.browser.showLibrary(.playlists, playlist: mix.id) } label: {
              HStack(spacing: 14) {
                MixArt(store: store, mix: mix, size: 48)
                Text(mix.name).font(.headline).lineLimit(1)
                Spacer()
                let n = store.entries(mix.id).count
                Text(n == 1 ? "1 song" : "\(n) songs").foregroundStyle(.secondary).fixedSize()
                Image(systemName: "chevron.right").foregroundStyle(.secondary)
              }.padding(.horizontal, 14).padding(.vertical, 10).contentShape(Rectangle())
            }.buttonStyle(.plain).background(.white.opacity(0.055), in: .rect(cornerRadius: 16))
          }
          ForEach(saved) { pin in
            HStack(spacing: 14) {
              Button {
                p.browser.push(.collection(pin.card))
              } label: {
                HStack(spacing: 14) {
                  CoverThumb(path: pin.image, size: 48, round: pin.card.kind == .artist)
                  VStack(alignment: .leading, spacing: 4) {
                    Text(pin.title).font(.headline)
                    Text(pin.subtitle).foregroundStyle(.secondary)
                  }.lineLimit(1)
                  Spacer()
                }.contentShape(Rectangle())
              }
              Button("Remove", systemImage: "bookmark.fill") { remove([.pin(pin)]) }
                .labelStyle(.iconOnly).foregroundStyle(Palette.champagne).help("Remove from Library")
                .accessibilityLabel("Remove " + pin.title + " from Library")
            }.buttonStyle(.plain).padding(.horizontal, 14).padding(.vertical, 10)
              .background(.white.opacity(0.055), in: .rect(cornerRadius: 16))
          }
        }
      }
    }
  }
  func detail(_ mix:Mix, compact:Bool)->some View {
    let list=store.entries(mix.id)
    let subset=list.filter{filter.isEmpty || ($0.recording.song.title+" "+$0.recording.song.artist).localizedCaseInsensitiveContains(filter)}
    return VStack(spacing:12) {
      if compact { TextField("Filter songs",text:$filter).textFieldStyle(.roundedBorder) }
      HStack {
        if !compact { TextField("Filter songs",text:$filter).textFieldStyle(.roundedBorder) }
        if choosing {
          let selection=list.filter{picked.contains($0.id)}
          Button("Add to…"){p.addSelection=selection.map(\.recording)}.disabled(selection.isEmpty)
          Button("Remove"){remove(selection.map(LibraryValue.entry));picked.removeAll()}.disabled(selection.isEmpty)
        } else {
          Button("Play",systemImage:"play.fill"){play(list)}.disabled(list.isEmpty)
          Button("Shuffle",systemImage:"shuffle"){play(list,shuffle:true)}.disabled(list.isEmpty)
        }
        Button(choosing ? "Cancel":"Select"){picked.removeAll();choosing.toggle()}
        Menu {
          Button("Rename…"){name=mix.name;rename=true}
          Button("Duplicate"){_ = store.append(list.map(\.recording),to:Mix(name:mix.name+" copy"),new:true)}
          Button("Add All to Queue"){for e in list {p.enqueue(e.track)}}
          Button("Use automatic cover"){var copy=mix;copy.cover=nil;store.edit([.mix(copy)])}
          Button("Export CSV…"){LibraryBackup.save(store,mix:mix)}
          Divider()
          Button("Delete Playlist",role:.destructive) {
            if remove([.mix(mix)] + list.map(LibraryValue.entry)) { p.browser.closePlaylist() }
          }
        } label:{Image(systemName:"ellipsis")}.menuIndicator(.hidden).fixedSize().help("Playlist options")
      }.buttonStyle(CollectionButton())
      ScrollView {
        LazyVStack(spacing:5) {
          if subset.isEmpty {Text(list.isEmpty ? "Use Add to Playlist from a song’s menu.":"No matching songs.").foregroundStyle(.secondary).padding(.top,55)}
          ForEach(subset){entry in row(entry,mix,list)}
        }
      }
    }
  }
  func row(_ e:MixEntry,_ mix:Mix,_ list:[MixEntry])->some View {
    HStack(spacing:10) {
      if filter.isEmpty {
        Image(systemName:"line.3.horizontal").foregroundStyle(.secondary).draggable(e.id.uuidString)
      }
      Button {
        if choosing {if !picked.insert(e.id).inserted {picked.remove(e.id)}} else {play(list,e)}
      } label:{
        HStack {
          if choosing {Image(systemName:picked.contains(e.id) ? "checkmark.circle.fill":"circle")}
          CoverThumb(path:e.recording.art,size:42)
          VStack(alignment:.leading) {Text(e.recording.song.title).fontWeight(.medium);Text(e.recording.song.artist).foregroundStyle(.secondary).font(.caption)}.lineLimit(1)
          Spacer()
        }.contentShape(Rectangle())
      }.buttonStyle(.plain)
      Menu {
        Button("Play Next"){p.enqueue(e.track,first:true)}
        Button("Add to Queue"){p.enqueue(e.track)}
        Button("Add to Playlist…"){p.addSelection=[e.recording]}
        Button("Use as Cover"){var m=mix;m.cover=e.id;store.edit([.mix(m)])}
        if let i=list.firstIndex(where:{$0.id==e.id}),filter.isEmpty {
          if i>0 {Button("Move Up"){store.move(e,to:list[i-1].id)}}
          if i<list.count-1 {Button("Move Down"){store.move(e,to:list[i+1].id)}}
        }
        Button("Remove",role:.destructive){remove([.entry(e)])}
      } label:{Image(systemName:"ellipsis")}.menuIndicator(.hidden).fixedSize().help("Song options")
    }.padding(7).background(.white.opacity(0.055),in:.rect(cornerRadius:10))
      .dropDestination(for:String.self){ items,_ in
        guard filter.isEmpty,let source=list.first(where:{$0.id.uuidString==items.first}) else{return false}
        store.move(source,to:e.id);return true
      }
  }
}
