import SwiftUI

// Only catalog metadata crosses the wire. Never decode remote file or artwork URLs.
struct SpaceTrack: Codable, Equatable {
  let video:String
  let song:SongInfo
  init?(_ item:LikedTrack) {
    guard item.source=="YouTube Music",let id=item.uri else{return nil}
    video=id; song=item.song
    guard valid else{return nil}
  }
  var valid:Bool {
    video.wholeMatch(of:/[A-Za-z0-9_-]{11}/) != nil && (0...86400).contains(song.duration)
      && !song.title.isEmpty && song.title.utf8.count+song.album.utf8.count+song.artist.utf8.count<700
  }
  var track:LikedTrack {
    .init(song:song,source:"YouTube Music",uri:video,file:nil,image:"https://i.ytimg.com/vi/"+video+"/hqdefault.jpg")
  }
}

private struct SpaceEvent:Codable {
  var id:UUID
  var name:String
  var action:String
  var serial=0
  var date=Date()
  var song:SpaceTrack?
  var position:Double=0
  var running=false
  var members:[String]=[]
  var queue:[SpaceTrack]=[]
  var reply:UUID?
  var ping:Double?
}

@MainActor @Observable final class Soundspace {
  private(set) var host=false
  private(set) var live=false
  private(set) var code=""
  private(set) var names=[String]()
  private(set) var lineup=[SpaceTrack]()
  private(set) var message=""
  var invitation=""
  var active:Bool {!code.isEmpty}
  var following:Bool {live && !host}
  @ObservationIgnored weak var player:Player?
  @ObservationIgnored private var wire:SpaceWire?
  @ObservationIgnored private var timer:Task<Void,Never>?
  @ObservationIgnored private var identity=UUID()
  @ObservationIgnored private var authority:UUID?
  @ObservationIgnored private var nickname=""
  @ObservationIgnored private var sequence=0
  @ObservationIgnored private var seen=[UUID:(String,Double,Int)]()
  @ObservationIgnored private var lastUpdate=0.0
  @ObservationIgnored private var lastCorrection=0.0
  @ObservationIgnored private var latency=0.0
  @ObservationIgnored private var applying=false
  @ObservationIgnored private var clock:Int=0
  @ObservationIgnored private var previousQueue:TrackQueue?
  private var now:Double {ProcessInfo.processInfo.systemUptime}

  func start(_ p:Player,name:String,create:Bool){
    guard !active else{return}
    nickname=String(name.trimmingCharacters(in:.whitespacesAndNewlines).prefix(32))
    guard !nickname.isEmpty else{message="Enter a display name.";return}
    guard let room=create ? SpaceInvite():SpaceInvite(invitation) else{message="Check the invitation link or code.";return}
    player=p;identity=UUID();host=create;code=room.code
    lastUpdate=now;clock=0;latency=0;lastCorrection=0
    connect(room)
    timer=Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for:.seconds(1))
        guard !Task.isCancelled,let self,self.active else{return}
        self.tick()
      }
    }
  }
  private func connect(_ room:SpaceInvite){
    message="Connecting…"
    let channel=SpaceWire(room)
    wire=channel
    channel.connected={ [weak self] in
      guard let self else{return}
      if self.host {self.live=true;self.lastUpdate=self.now;self.message="Room open";self.snapshot()}
      else {self.message="Waiting for the host…";self.ping()}
    }
    channel.received={ [weak self] in self?.receive($0) }
    channel.lost={ [weak self] in
      self?.wire=nil
      self?.message="Reconnecting…"
    }
    channel.start()
  }
  private func tick(){
    clock+=1
    seen=seen.filter{now-$0.value.1<16}
    if clock>=21600 {leave("Session expired. Start a new Soundspace.");return}
    if host && wire?.ready != true && now-lastUpdate>30 {leave("Connection lost. Start a new Soundspace.");return}
    if !host && now-lastUpdate>18 {leave("Host unavailable. Check your code or reconnect.");return}
    if wire==nil {
      if clock%3==0,let invite=SpaceInvite(code){connect(invite)}
      return
    }
    if host && live && wire?.ready==true {lastUpdate=now;snapshot()}
    else if !host && (clock%5==0 || !live) {ping()}
  }
  private func ping(){
    var request=event("join");request.ping=now;send(request)
  }
  private func event(_ action:String)->SpaceEvent{
    sequence+=1
    return SpaceEvent(id:identity,name:nickname,action:action,serial:sequence)
  }
  private func send(_ packet:SpaceEvent){
    if let bytes=try? JSONEncoder().encode(packet){wire?.send(bytes)}
  }
  private func snapshot(reply:SpaceEvent?=nil){
    guard host,live,let p=player else{return}
    var state=event("state")
    state.members=[nickname]+seen.values.map{$0.0}.sorted()
    if p.streaming {
      state.song=p.current.flatMap(SpaceTrack.init)
      state.position=p.playbackPosition
      state.running=p.playing
      state.queue=p.upcoming.prefix(20).compactMap(SpaceTrack.init)
    }
    state.reply=reply?.id;state.ping=reply?.ping
    if names != state.members {names=state.members}
    if lineup != state.queue {lineup=state.queue}
    send(state)
  }
  @discardableResult func request(_ action:String,item:LikedTrack?=nil,position:Double=0)->Bool {
    guard following,!applying else{return false}
    var command=event(action)
    if let item {
      guard let song=SpaceTrack(item) else{return false}
      command.song=song
    }
    command.position=position
    send(command)
    return true
  }
  func forward(_ control:Control)->Bool {
    guard following,!applying else{return false}
    switch control {
    case .toggle:return request("toggle")
    case .next:return request("next")
    case .previous:return request("previous")
    case .seek(let time):return request("seek",position:time)
    default:return false
    }
  }
  private func receive(_ bytes:Data){
    guard let p=player,let e=try? JSONDecoder().decode(SpaceEvent.self,from:bytes),
          e.id != identity,abs(e.date.timeIntervalSinceNow)<90,e.name.count<=32,
          e.serial>(seen[e.id]?.2 ?? 0),e.song?.valid != false,
          (0...86400).contains(e.position),e.queue.count<=20,e.queue.allSatisfy(\.valid) else{return}
    if host {
      guard live,e.action != "state" else{return}
      if e.action=="leave" {seen[e.id]=nil;snapshot();return}
      if e.action=="join" {
        guard seen.count<24 || seen[e.id] != nil else{return}
        seen[e.id]=(e.name,now,e.serial);snapshot(reply:e);return
      }
      guard seen[e.id] != nil else{return}
      seen[e.id]=(e.name,now,e.serial)
      switch e.action {
      case "play":if let song=e.song {p.playStream(song.track)}
      case "queue","first":
        if let song=e.song {
          if !p.streaming || p.current==nil {p.playStream(song.track)}
          else {p.enqueue(song.track,first:e.action=="first")}
        }
      case "toggle" where p.streaming:p.control(.toggle)
      case "previous" where p.streaming:p.control(.previous)
      case "next" where p.streaming:p.control(.next)
      case "seek" where p.streaming:p.seek(e.position)
      default:return
      }
      snapshot()
    } else {
      guard authority==nil || e.id==authority else{return}
      if e.action=="end",authority==e.id {leave("The host ended the room.");return}
      guard e.action=="state",e.members.count<=25,e.members.allSatisfy({$0.count<=32}),
            live || e.reply==identity else{return}
      if e.reply==identity,let ping=e.ping {latency=min(0.6,max(0,(now-ping)/2))}
      if !live {
        previousQueue=p.manual
        p.clearQueue()
        if p.playing || p.connecting {p.control(.toggle)}
      }
      authority=e.id;lastUpdate=now;seen[e.id]=(e.name,now,e.serial)
      if !live {live=true}
      if names != e.members {names=e.members}
      if lineup != e.queue {lineup=e.queue}
      message="Connected to "+e.name
      applying=true
      defer {applying=false}
      guard let song=e.song else {
        if p.playing {p.control(.toggle)}
        message="Waiting for a song";return
      }
      if !p.streaming || p.uri != song.video {
        p.playStream(song.track)
        lastCorrection=0
        return
      }
      if !p.error.isEmpty {message="This track is unavailable on your Mac.";return}
      if p.connecting {return}
      let target=e.position+(e.running ? latency:0)
      if abs(p.playbackPosition-target)>0.55 && now-lastCorrection>1.5 {
        p.seek(target);lastCorrection=now
      }
      if p.playing != e.running {p.control(.toggle)}
    }
  }
  func leave(_ note:String=""){
    let channel=wire
    if live {send(event(host ? "end":"leave"))}
    timer?.cancel();timer=nil;wire=nil
    Task {try? await Task.sleep(for:.milliseconds(400));channel?.close()}
    live=false;host=false;code="";message=note;names=[];lineup=[]
    authority=nil;seen=[:]
    if let previousQueue,let p=player {
      p.manual=previousQueue
      if p.playing || p.connecting {p.control(.toggle)}
    }
    previousQueue=nil;player=nil
  }
}

struct SoundspacePage:View {
  let p:Player
  @Bindable var room:Soundspace
  @AppStorage("soundspace.nickname") private var nickname=""
  @AppStorage("profile.name") private var profileName=""
  @State private var copied=false
  private var accent:Color { Color(rgb:p.accent) }
  private func copy(_ value:String){
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(value,forType:.string)
    copied=true
  }
  private func card<Content:View>(@ViewBuilder _ content:()->Content)->some View {
    VStack(alignment:.leading,spacing:15,content:content)
      .padding(20).frame(maxWidth:.infinity,alignment:.leading).scarrlettGlass(20)
  }
  var body:some View {
    ScrollView {
      VStack(alignment:.leading,spacing:16) {
        HStack(spacing:14) {
          Image(systemName:"person.2.fill").font(.title).foregroundStyle(accent)
            .frame(width:54,height:54).background(accent.opacity(0.13),in:Circle())
          VStack(alignment:.leading,spacing:4){
            Text("Soundspace").font(.system(size:32,weight:.bold,design:.rounded))
            Text("Listen together from anywhere. Everyone can pick the next song.").foregroundStyle(.secondary)
          }
          Spacer()
          if room.active {
            Button(room.host ? "End room":"Leave"){room.leave()}.buttonStyle(.glass)
          }
        }
        if !room.message.isEmpty {
          Label(room.message,systemImage:room.live ? "waveform":"info.circle").foregroundStyle(accent)
        }
        if !room.active {
          card {
            HStack {
              Text("Your name").font(.headline)
              Spacer()
              TextField("Display name",text:$nickname).frame(maxWidth:240)
            }
            Divider()
            HStack {
              VStack(alignment:.leading,spacing:5){
                Text("Start a Soundspace").font(.title3.bold())
                Text("Share your current YouTube Music song and up to 20 upcoming tracks. Anyone with the invite can join and control playback.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
              }
              Spacer()
              Button("Start",systemImage:"plus"){room.start(p,name:nickname,create:true)}.buttonStyle(.glassProminent)
            }
          }
          card {
            Text("Join friends").font(.title3.bold())
            HStack {
              TextField("Paste a code or invitation link",text:$room.invitation)
              Button("Join"){room.start(p,name:nickname,create:false)}.buttonStyle(.glassProminent)
                .disabled(room.invitation.isEmpty)
            }
            Text("Joining switches this Mac to the room’s music. Each person streams separately in Scarrlett.").foregroundStyle(.secondary)
          }
        } else if room.live {
          card {
            HStack {
              Label("Listeners · "+String(room.names.count),systemImage:"person.2").font(.headline)
              Spacer()
              if copied { Image(systemName:"checkmark").accessibilityLabel("Copied") }
              Button("Copy code"){copy(room.code)}.buttonStyle(.glass)
              Button("Copy invite",systemImage:"link"){copy(SpaceInvite.prefix+room.code)}.buttonStyle(.glassProminent)
            }
            Text(room.names.joined(separator:"   ·   ")).foregroundStyle(.secondary)
            Divider()
            Text(p.streaming ? p.info?.title ?? "Choose a song":"Choose a song").font(.title2.bold()).lineLimit(2)
            Text("Use Search, Home or Library to play a YouTube Music track for everyone. Add songs with Queue. Volume stays local.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
          }
          card {
            Text("Up next").font(.headline)
            if room.lineup.isEmpty {Text("No songs queued yet.").foregroundStyle(.secondary)}
            ForEach(Array(room.lineup.enumerated()),id:\.offset){ _,song in
              Button {p.playStream(song.track)} label:{
                HStack {
                  Image(systemName:"play.fill").foregroundStyle(accent)
                  Text(song.song.title).bold()
                  Text(song.song.artist).foregroundStyle(.secondary)
                  Spacer()
                }.lineLimit(1).contentShape(Rectangle())
              }.buttonStyle(.plain)
            }
          }
        }
      }.textFieldStyle(.roundedBorder).controlSize(.large).tint(accent)
        .padding(.horizontal,10).padding(.vertical,16).frame(maxWidth:830).frame(maxWidth:.infinity)
    }
    .onAppear {if nickname.isEmpty {nickname=profileName.isEmpty ? "Listener":profileName}}
    .onChange(of:room.code){copied=false}
  }
}
