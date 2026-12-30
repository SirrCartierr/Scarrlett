import SwiftUI

@main @MainActor struct LibraryTests {
  static func main() throws {
    _=NSApplication.shared
    let root=URL.temporaryDirectory.appending(path:UUID().uuidString)
    let domain="test.scarrlett."+UUID().uuidString
    let defaults=UserDefaults(suiteName:domain)!
    defer {defaults.removePersistentDomain(forName:domain);try? FileManager.default.removeItem(at:root)}
    let guest=CollectionStore(directory:root,defaults:defaults)
    let a=LikedTrack(song:PreviewSong.info,source:"YouTube Music",uri:"aaaaaaaaaaa",file:nil,image:"file:///private/local.jpg")
    var b=LikedTrack(song:a.song,source:a.source,uri:"bbbbbbbbbbb",file:nil)
    b.image="https://i.ytimg.com/cover?token=private"
    let local=LikedTrack(song:a.song,source:"Local",uri:nil,file:URL(fileURLWithPath:"/private/demo.mp3"))
    defaults.set(try JSONEncoder().encode([a,b,local]),forKey:"likedSongs.v1")
    defaults.set(0.5,forKey:"timing.video.aaaaaaaaaaa")
    let likes=Likes(defaults,directory:root.appending(path:"covers"))
    let player=Player(library:guest,likes:likes)
    precondition(guest.available && guest.pending.isEmpty && likes.items.count==3)
    precondition(guest.transferable.count==3 && SavedRecording(local)==nil)
    likes.set(a.song,source:a.source,uri:a.uri,file:nil,value:-1)
    precondition(likes.rating(a.song,video:a.uri) == -1 && likes.rating(b.song,video:b.uri)==1)
    guest.migrate([a,b])
    player.restoreLibrary()
    precondition(likes.items.count==2 && likes.items.last?.source=="Local")
    let x=SavedRecording(a)!,y=SavedRecording(b)!
    let mix=Mix(name:"Rain on the way home")
    precondition(guest.append([x,y,x],to:mix,new:true))
    let entries=guest.entries(mix.id)
    var queue=TrackQueue();queue.replace(entries.map(\.track))
    precondition(queue.items.count==3)
    guest.move(entries[2],to:entries[0].id)
    precondition(guest.entries(mix.id).map(\.id)==[entries[2].id,entries[0].id,entries[1].id])
    precondition(guest.edit([.history([x]),.resume(ResumePoint(song:y,seconds:11,waiting:[x,x]))]))
    let backup=try JSONEncoder().encode(LibraryBackup(items:guest.transferable))
    let serialized=String(decoding:backup,as:UTF8.self)
    for word in ["private","token=","history","resume","mp3"] {precondition(!serialized.contains(word))}
    let copy=try JSONDecoder().decode(LibraryBackup.self,from:backup)
    let id=UUID(),directory=root.appending(path:"owner")
    let initial=CollectionStore(directory:directory,defaults:defaults,owner:id)
    precondition(initial.merge(copy.items) && initial.merge(copy.items))
    let db=CollectionStore(directory:directory,defaults:defaults,owner:id)
    precondition(db.pending.count==copy.items.count && db.pending.map(\.op)==initial.pending.map(\.op))
    precondition(db.entries(mix.id)==guest.entries(mix.id))
    let sent=db.pending
    let changes=sent.enumerated().map{CloudRow(key:$1.key,revision:Int64($0+1),op:$1.op,value:$1.value)}
    var renamed=mix;renamed.name="Midnight"
    db.edit([.mix(renamed)])
    try db.receive(SyncBatch(changes:changes,conflicts:[]),sent:sent)
    precondition(db.pending.count==1 && db.conflicts.isEmpty && db.mixes.first?.name=="Midnight")
    let key=LibraryValue.mix(mix).key
    let remote=CloudRow(key:key,revision:db.cursor+1,op:UUID(),value:nil)
    try db.receive(SyncBatch(changes:[remote],conflicts:[remote]),sent:db.pending)
    precondition(db.conflicts==[key] && db.pending.isEmpty)
    db.resolve(key,keepMine:true)
    precondition(db.pending.first?.base==remote.revision)
    try db.receive(SyncBatch(changes:[CloudRow(key:key,revision:db.cursor+1,op:UUID(),value:nil)],conflicts:[]),sent:db.pending)
    db.resolve(key,keepMine:false)
    precondition(db.merge(copy.items) && db.mixes.isEmpty && db.pending.isEmpty && db.conflicts.isEmpty)
    let other=CollectionStore(directory:root.appending(path:"other"),defaults:defaults,owner:UUID())
    precondition(other.values.isEmpty && other.cursor==0)
    print("PASS migration, recording identity, duplicate playlist entries, order, backups, isolation, relaunch, conflicts and removals")
    var callbackReceived=false
    let endpoint=URL(string:Cloud.callback+"?code=sample")!
    let callback=LoginWindow.completion { url in
      MainActor.assertIsolated()
      callbackReceived=(url==endpoint)
    }
    DispatchQueue(label:"scarrlett.test.authentication.reply").async {
      dispatchPrecondition(condition:.notOnQueue(.main))
      callback(endpoint,nil)
    }
    let deadline=Date().addingTimeInterval(3)
    while !callbackReceived && Date()<deadline {
      RunLoop.main.run(until:Date().addingTimeInterval(0.01))
    }
    precondition(callbackReceived)
    print("PASS background authentication reply delivered on the main actor")
    let ok=try Cloud.code(URL(string:Cloud.callback+"?code=sample")!)
    precondition(ok=="sample")
    for suffix in ["?code=sample#","?code=sample#sb=","?sb=&code=sample","?code=sample&source=app","?code=sample&"] {
      let code=try Cloud.code(URL(string:Cloud.callback+suffix)!)
      precondition(code=="sample")
    }
    for bad in ["https://oauth/return?code=sample","com.sirrcartierr.scarrlett://user@oauth/return?code=x",
                "com.sirrcartierr.scarrlett://oauth/wrong?code=x",Cloud.callback+"?code=x&error=failed",
                Cloud.callback+"?code=x#code=second",Cloud.callback+"?code=x#access_token=demo",Cloud.callback+"?code=x&code=y",Cloud.callback+"?error=cancel"] {
      precondition((try? Cloud.code(URL(string:bad)!))==nil)
    }
    let verifier=try Cloud.verifier()
    precondition(!Cloud.loginURL(verifier).absoluteString.contains(verifier))
    func publication(_ tag:String,_ draft:Bool=false,_ beta:Bool=false,_ zip:Bool=true)->PublishedVersion{
      PublishedVersion(tag_name:tag,prerelease:beta,draft:draft,assets:zip ? [.init(name:"Scarrlett-"+tag.dropFirst().prefix(while: { $0 != "-" })+".zip")]:[])
    }
    for item in [publication("v1.2.0"),publication("v1.1.8"),publication("v2.0.0",true),publication("v2.0.0",false,true),publication("v2.0.0",false,false,false),publication("v1.3.0-rc")] {
      precondition(PublishedVersion.newest([item],after:"1.2.0")==nil)
    }
    precondition(PublishedVersion.newest([publication("v1.10.0")],after:"1.2.0")=="1.10.0")
    precondition(PublishedVersion.newest([publication("v1.2.0")],after:"1.2.0-beta.4")=="1.2.0")
    precondition(PublishedVersion.newest([publication("v1.2.0-beta.5",false,true)],after:"1.2.0-beta.4")=="1.2.0-beta.5")
    let glass = [publication("v1.2.0-beta.6",false,true)]
    precondition(PublishedVersion.newest(glass,after:"1.2.0-beta.5")=="1.2.0-beta.6")
    precondition(PublishedVersion.newest(glass,after:"1.2.0-beta.6")==nil)
    precondition(PublishedVersion.newest(glass,after:"1.1.8")==nil)
    let settingsRelease = [publication("v1.2.0-beta.7",false,true)]
    for prior in ["1.2.0-beta.4","1.2.0-beta.5","1.2.0-beta.6"] {
      precondition(PublishedVersion.newest(settingsRelease,after:prior)=="1.2.0-beta.7")
    }
    for current in ["1.2.0-beta.7","1.1.8","1.2.0"] {
      precondition(PublishedVersion.newest(settingsRelease,after:current)==nil)
    }
    let previews = [publication("v1.2.0-beta.10",false,true),publication("v1.2.0-beta.9",false,true),
                    publication("v1.3.0-beta.1",false,true,false),publication("v1.3.0-beta.2",true,true),
                    publication("v1.3.0-beta.3"),publication("v1.3.0-beta.4/other",false,true)]
    precondition(PublishedVersion.newest(previews,after:"1.2.0-beta.4") == "1.2.0-beta.10")
    precondition(PublishedVersion.newest(previews,after:"1.2.0-beta.10") == nil)
    precondition(PublishedVersion.newest(previews,after:"1.1.8") == nil)
    precondition(PublishedVersion.newest(previews + [publication("v1.2.0")],after:"1.2.0-beta.4") == "1.2.0")
    print("PASS OAuth callback, verifier, preview and stable ordering, drafts and missing builds")
    let proof=URL(fileURLWithPath:".build/v1/library")
    try FileManager.default.createDirectory(at:proof,withIntermediateDirectories:true)
    func shot<V:View>(_ v:V,_ name:String,_ w:CGFloat,_ h:CGFloat)throws {
      let host=NSHostingView(rootView:v.environment(ConnectionHub()).environment(\.colorScheme,.dark).background(Color(rgb:0x1a1517)))
      host.frame=NSRect(x:0,y:0,width:w,height:h)
      let win=NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false)
      win.appearance=NSAppearance(named:.darkAqua);win.contentView=host
      host.layoutSubtreeIfNeeded();RunLoop.main.run(until:Date().addingTimeInterval(0.25));host.layoutSubtreeIfNeeded()
      let bitmap=host.bitmapImageRepForCachingDisplay(in:host.bounds)!
      host.cacheDisplay(in:host.bounds,to:bitmap)
      try bitmap.representation(using:.png,properties:[:])!.write(to:proof.appending(path:name+".png"))
      win.contentView=nil
    }
    let nav = player.browser
    precondition(Destination.allCases.map(\.rawValue) == ["Home", "Explore", "Now Playing", "Library"])
    nav.select(.library)
    precondition(nav.librarySection == .liked && nav.playlistID == nil)
    nav.showLibrary(.playlists, playlist: mix.id)
    nav.select(.player)
    nav.back()
    precondition(nav.active == .library && nav.playlistID == mix.id)
    nav.select(.home)
    nav.select(.library)
    precondition(nav.playlistID == mix.id)
    nav.back()
    precondition(nav.active == .library && nav.librarySection == .playlists && nav.playlistID == nil)
    nav.push(.category("Focus"))
    nav.select(.home)
    nav.showLibrary(.playlists)
    precondition(nav.active == .library && nav.path.isEmpty)
    nav.showLibrary(.playlists, playlist: mix.id)
    nav.select(.library)
    precondition(nav.playlistID == nil)
    let names = ["A quiet evening", "Warm lights", "Night driving"]
    for (i, section) in [LibrarySection.albums, .artists, .saved].enumerated() {
      let kind = [Kind.album, .artist, .playlist][i]
      precondition(section.pinKind == kind)
      let card = MusicCard(id:"pin-\(i)",kind:kind,title:names[i],subtitle:kind.rawValue,image:nil)
      guest.toggle(card)
      nav.showLibrary(section)
      nav.push(.collection(card))
      nav.back()
      precondition(nav.active == .library && nav.librarySection == section && nav.path.isEmpty)
      precondition(guest.pins.filter { $0.type == section.pinKind?.rawValue }.count == 1)
    }
    precondition(guest.entries(mix.id).map(\.id) == [entries[2].id,entries[0].id,entries[1].id])
    print("PASS library sections, shortcut, tab retention, Now Playing, back stack and saved collection types")

    defaults.set(false,forKey:"motion")
    player.select("YouTube Music")
    nav.loading = true
    for section in LibrarySection.allCases {
      nav.showLibrary(section)
      try shot(Deck(p:player).defaultAppStorage(defaults),"library-\(section)",1060,686)
    }
    nav.showLibrary(.liked)
    try shot(Deck(p:player).defaultAppStorage(defaults),"library-small",750,520)
    try shot(MyLibrary(p:player).foregroundStyle(.white),"library-narrow",388,290)
    nav.showLibrary(.saved)
    try shot(MyLibrary(p:player).foregroundStyle(.white),"saved-narrow",388,290)
    var longName = mix
    longName.name = String(repeating: "A very long title ", count: 8)
    guest.edit([.mix(longName)])
    nav.showLibrary(.playlists,playlist:mix.id)
    try shot(MyLibrary(p:player).foregroundStyle(.white),"detail-narrow",388,290)
    try shot(Deck(p:player).defaultAppStorage(defaults),"library-detail",1060,686)
    nav.showLibrary(.artists)
    guest.edit([],remove:guest.pins.map { "pin." + $0.id })
    try shot(MyLibrary(p:player).foregroundStyle(.white),"empty",388,290)
    try shot(AddToMix(p:player,songs:[x]),"add",380,400)
    let accounts=Accounts(guest:player)
    accounts.session=CloudSession(access_token:"",refresh_token:"",expires_at:0,user:.init(id:id,email:"listener@example.org"))
    precondition(SettingItem.matches("photo")==[.identity])
    precondition(SettingItem.matches("backup")==[.data])
    precondition(SettingItem.matches("karaoke")==[.editor])
    precondition(SettingsPage.allCases.flatMap(\.items).count==SettingItem.allCases.count)
    precondition(LibrarySection.liked.profileCount(player)==likes.items.count)
    precondition(LibrarySection.playlists.profileCount(player)==guest.mixes.count)
    defaults.set("Rose",forKey:"profile.name")
    precondition(UserDefaults(suiteName:domain)?.string(forKey:"profile.name")=="Rose")
    let secondDomain=domain+".second"
    let second=UserDefaults(suiteName:secondDomain)!
    defer {second.removePersistentDomain(forName:secondDomain)}
    let avatar=ProfileEditor.thumbnail(proof.appending(path:"library-liked.png"))!
    precondition(avatar.count<500000 && NSImage(data:avatar)!.size.width<=384)
    defaults.set(avatar,forKey:"profile.photo")
    defaults.set(true,forKey:"syncHistory")
    precondition(second.data(forKey:"profile.photo")==nil && second.string(forKey:"profile.name")==nil)
    precondition(ProfileEditor.thumbnail(root.appending(path:"missing.jpg"))==nil)
    defaults.set(true,forKey:"profile.pending")
    let request=ProfileRequest(defaults)
    precondition(request.expected==0 && request.display_name=="Rose" && request.photo==avatar)
    let profileReply=RemoteProfile(revision:1,name:"Rose",photo:avatar,accepted:true)
    precondition(profileReply.valid)
    profileReply.apply(to:second)
    precondition(ProfileRequest(second).expected==nil && second.data(forKey:"profile.photo")==avatar)
    precondition(!RemoteProfile(revision:2,name:"Rose",photo:Data([1,2]),accepted:true).valid)
    defaults.set(false,forKey:"profile.pending")
    defaults.removeObject(forKey:"profile.photo")
    try shot(Deck(p:player,accounts:accounts).defaultAppStorage(defaults),"profile-button",1060,686)
    second.set(0xff4278,forKey:"profileAccent")
    Palette.migrate(second)
    precondition(second.integer(forKey:"previousAccent")==0xff4278 && second.integer(forKey:"profileAccent")==Palette.gold)
    second.set(0x113355,forKey:"profileAccent")
    Palette.migrate(second)
    precondition(second.integer(forKey:"profileAccent")==0x113355)
    precondition(SettingItem.matches("Équaliser")==[.eq] && SettingItem.matches("log masuk google")==[.sync])
    let integrated=Deck(p:player,accounts:accounts).defaultAppStorage(defaults)
    let host=NSHostingView(rootView:integrated.environment(ConnectionHub()))
    let window=NSWindow(contentRect:NSRect(x:0,y:0,width:1060,height:686),styleMask:[.titled],backing:.buffered,defer:false)
    window.contentView=host
    host.layoutSubtreeIfNeeded()
    let count=NSApp.windows.filter{$0.styleMask.contains(.titled)}.count
    for _ in 0..<20 {
      accounts.selectSettings(.general)
      host.layoutSubtreeIfNeeded()
      RunLoop.main.run(until:Date().addingTimeInterval(0.04))
      precondition(accounts.showingSettings && accounts.player === player && NSApp.windows.filter{$0.styleMask.contains(.titled)}.count==count)
      accounts.closeSettings()
      RunLoop.main.run(until:Date().addingTimeInterval(0.04))
    }
    window.contentView=nil
    print("PASS integrated Settings x20 and accent migration")
    accounts.selectSettings(.general)
    for w:CGFloat in [750,820,930,1096,1300,1060,1440] {
      try shot(integrated,"deck-setup-\(Int(w))",w,w==1060 ? 686:w==1440 ? 900:520)
    }
    accounts.selectSettings(.profile)
    try shot(integrated,"deck-profile",1060,686)
    accounts.editingProfile=true
    try shot(integrated,"deck-edit",750,520)
    accounts.editingProfile=false
    accounts.selectSettings(.account)
    try shot(integrated,"deck-account",930,520)
    accounts.settingsQuery="zzznothing"
    try shot(integrated,"deck-empty",820,520)
    accounts.closeSettings()
    defaults.set(root.path,forKey:"offlineFolder")
    for page in SettingsPage.allCases {
      accounts.settingsPage=page
      try shot(AccountPanel(accounts:accounts).defaultAppStorage(defaults),"settings-"+page.rawValue,960,680)
    }
    for page in [SettingsPage.general,.account,.sound,.appearance,.downloads,.lyrics] {
      accounts.settingsPage=page
      try shot(AccountPanel(accounts:accounts).defaultAppStorage(defaults),"compact-"+page.rawValue,410,480)
    }
    accounts.settingsQuery="lyrics"
    try shot(AccountPanel(accounts:accounts).defaultAppStorage(defaults),"settings-results",960,680)
    accounts.selectSettings(.profile)
    precondition(accounts.settingsQuery.isEmpty)
    try shot(AccountPanel(accounts:accounts).defaultAppStorage(defaults),"profile-compact",410,480)
    precondition(defaults.bool(forKey:"syncHistory") && !defaults.bool(forKey:"syncResume"))
    try shot(ProfileEditor(name:"Rose",photo:avatar,save:{_,_ in preconditionFailure()}),"editor",378,370)
    accounts.session=nil
    try shot(AccountPanel(accounts:accounts).defaultAppStorage(defaults),"profile-guest",960,680)
    let audio=root.appending(path:"fixture.wav")
    try PreviewSong.audio().write(to:audio)
    player.tracks=[audio,audio]
    defaults.set(true,forKey:"normalize")
    defaults.set(3.0,forKey:"bass")
    let start=Date()
    for fade in [0.0,1.0] {
      defaults.set(fade,forKey:"fade")
      player.index=0
      player.select("Local")
      player.control(.volume(0))
      player.seek(player.duration-1.4)
      player.control(.toggle)
      let end=Date().addingTimeInterval(3)
      while Date()<end && player.index==0 {
        player.tick()
        RunLoop.main.run(until:Date().addingTimeInterval(0.025))
      }
      precondition(player.index==1 && player.playing && player.audio?.volume==0)
      if fade>0 {precondition(player.time>0.35)}
      player.control(.toggle)
      player.seek(1)
      precondition(!player.playing && player.time==1)
      player.stop()
    }
    print("PASS muted local handoffs, seek and pause in",Date().timeIntervalSince(start))
    print("PASS settings routing, profile counts and presentation")
    let updates=Updates()
    updates.newer="1.3.0"
    try shot(UpdatePanel(model:updates),"updates",438,390)
    print("PASS rendered all Library sections, narrow and empty states, long playlist, add, account and update sheets")
  }
}
