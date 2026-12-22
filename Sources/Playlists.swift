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
                    if selected==mix.id {Image(systemName:"checkmark").foregroundStyle(.pink)}
                  }.padding(6).contentShape(Rectangle())
                }.buttonStyle(.plain)
              }
            }
          }.frame(maxHeight:180)
        }
      }
      TextField("New playlist name",text:$name).textFieldStyle(.roundedBorder)
        .onChange(of:name) {selected=nil}
      if !p.library.issue.isEmpty {Text(p.library.issue).foregroundStyle(.pink)}
      HStack {
        Spacer()
        Button("Cancel"){dismiss()}.keyboardShortcut(.cancelAction)
        Button("Done") {
          if let selected,!p.library.mixes.contains(where:{$0.id==selected}) {self.selected=nil;return}
          let mix=p.library.mixes.first{$0.id==selected} ?? Mix(name:clean)
          if p.library.append(songs,to:mix,new:create) {dismiss()}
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

struct MyLibrary:View {
  let p:Player
  var store:CollectionStore {p.library}
  @Environment(\.dismiss) private var dismiss
  @State private var selected:UUID?
  @State private var section="Playlists"
  @State private var search=""
  @State private var name=""
  @State private var rename=false
  @State private var create=false
  @State private var undo=[LibraryValue]()
  @State private var picked=Set<UUID>()
  @State private var choosing=false
  @State private var toAdd:[SavedRecording]?
  let sections=["Playlists","Albums","Artists","Saved Playlists"]
  func matches(_ s:String)->Bool {search.isEmpty || s.localizedCaseInsensitiveContains(search)}
  func activate(_ mix:Mix?) {
    selected=mix?.id; search="";picked.removeAll();choosing=false
  }
  func play(_ list:[MixEntry],_ start:MixEntry?=nil,shuffle:Bool=false) {
    let tracks=list.map(\.track)
    guard let first=start?.track ?? (shuffle ? tracks.randomElement():tracks.first) else{return}
    let full=shuffle ? [first]+tracks.filter{$0.queueID != first.queueID}:tracks
    p.startCollection(full,at:first);p.control(.shuffle(shuffle));dismiss()
  }
  func remove(_ values:[LibraryValue]) {
    if store.edit([],remove:values.map(\.key)) {undo=values}
  }
  var body:some View {
    let current=store.mixes.first{$0.id==selected}
    VStack(alignment:.leading,spacing:12) {
      HStack {
        if current != nil {Button("Back",systemImage:"chevron.left"){activate(nil)}.labelStyle(.iconOnly)}
        Text(current?.name ?? "Your Library").font(.system(size:23,weight:.bold,design:.rounded)).lineLimit(1)
        Spacer()
        if !undo.isEmpty {Button("Undo"){if store.edit(undo){undo=[]}}}
        if current==nil {
          Button("New Playlist",systemImage:"plus"){create=true}
          Menu {
            Button("Export Library…"){LibraryBackup.save(store)}
            Button("Import Backup…"){LibraryBackup.read(p)}
          } label:{Image(systemName:"ellipsis")}.menuIndicator(.hidden).fixedSize().help("Library backup")
        }
        Button("Done"){dismiss()}.keyboardShortcut(.cancelAction)
      }.buttonStyle(CollectionButton())
      if let mix=current {detail(mix)} else {browse}
      if !store.issue.isEmpty {Text(store.issue).font(.callout).foregroundStyle(.pink)}
    }.padding(22).frame(width:625,height:430).preferredColorScheme(.dark)
      .sheet(isPresented:$create){AddToMix(p:p,songs:[])}
      .sheet(isPresented:Binding(get:{toAdd != nil},set:{if !$0{toAdd=nil}})){AddToMix(p:p,songs:toAdd ?? [])}
      .alert("Rename playlist",isPresented:$rename) {
        TextField("Playlist name",text:$name)
        Button("Cancel",role:.cancel){}
        Button("Save"){if var m=current {m.name=name.trimmingCharacters(in:.whitespacesAndNewlines);store.edit([.mix(m)])}}
          .disabled(name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || name.count>160)
      }
  }
  var browse:some View {
    VStack(spacing:12) {
      Picker("Collection",selection:$section){ForEach(sections,id:\.self){Text($0)}}.labelsHidden().pickerStyle(.segmented)
        .onChange(of:section){search=""}
      TextField("Find in "+section,text:$search).textFieldStyle(.roundedBorder)
      ScrollView {
        LazyVStack(spacing:6) {
          if section=="Playlists" {
            let mixes=store.mixes.filter{matches($0.name)}
            if mixes.isEmpty {Text(search.isEmpty ? "Create your first playlist or add a song from its menu.":"No matching playlists.").foregroundStyle(.secondary).padding(.top,55)}
            ForEach(mixes){mix in
              HStack {
                Button{activate(mix)}label:{
                  HStack(spacing:12) {
                    MixArt(store:store,mix:mix,size:46)
                    Text(mix.name).font(.headline).lineLimit(1)
                    Spacer()
                    Text("\(store.entries(mix.id).count)").foregroundStyle(.secondary)
                    Image(systemName:"chevron.right").foregroundStyle(.secondary)
                  }.padding(6).contentShape(Rectangle())
                }.buttonStyle(.plain)
              }.background(.white.opacity(0.055),in:.rect(cornerRadius:12))
            }
          } else {
            let pins=store.pins.filter{($0.type==section || (section=="Saved Playlists" && $0.type=="Playlists")) && matches($0.title+" "+$0.subtitle)}
            if pins.isEmpty {Text("Choose Save to Library from a collection menu.").foregroundStyle(.secondary).padding(.top,55)}
            ForEach(pins){pin in
              HStack {
                Button {
                  p.browser.push(.collection(pin.card));dismiss()
                } label:{
                  HStack {CoverThumb(path:pin.image,size:46);Text(pin.title).lineLimit(1);Spacer()}.contentShape(Rectangle())
                }
                Button("Remove",systemImage:"bookmark.fill"){remove([.pin(pin)])}.labelStyle(.iconOnly)
              }.buttonStyle(.plain).padding(6)
            }
          }
        }
      }
    }
  }
  func detail(_ mix:Mix)->some View {
    let list=store.entries(mix.id)
    let subset=list.filter{matches($0.recording.song.title+" "+$0.recording.song.artist)}
    return VStack(spacing:12) {
      HStack {
        TextField("Filter songs",text:$search).textFieldStyle(.roundedBorder)
        if choosing {
          let selection=list.filter{picked.contains($0.id)}
          Button("Add to…"){toAdd=selection.map(\.recording)}.disabled(selection.isEmpty)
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
          Button("Delete Playlist",role:.destructive){remove([.mix(mix)]+list.map(LibraryValue.entry));activate(nil)}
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
      if search.isEmpty {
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
        Button("Add to Playlist…"){toAdd=[e.recording]}
        Button("Use as Cover"){var m=mix;m.cover=e.id;store.edit([.mix(m)])}
        if let i=list.firstIndex(where:{$0.id==e.id}),search.isEmpty {
          if i>0 {Button("Move Up"){store.move(e,to:list[i-1].id)}}
          if i<list.count-1 {Button("Move Down"){store.move(e,to:list[i+1].id)}}
        }
        Button("Remove",role:.destructive){remove([.entry(e)])}
      } label:{Image(systemName:"ellipsis")}.menuIndicator(.hidden).fixedSize().help("Song options")
    }.padding(7).background(.white.opacity(0.055),in:.rect(cornerRadius:10))
      .dropDestination(for:String.self){ items,_ in
        guard search.isEmpty,let source=list.first(where:{$0.id.uuidString==items.first}) else{return false}
        store.move(source,to:e.id);return true
      }
  }
}
