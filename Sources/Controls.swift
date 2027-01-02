import CoreAudio
import AVFoundation
import SwiftUI

private func timestamp(_ seconds:Double)->String {
  let t=Int(max(0,seconds.isFinite ? seconds:0))
  if t>=3600 {return String(format:"%d:%02d:%02d",t/3600,(t/60)%60,t%60)}
  return String(format:"%d:%02d",t/60,t%60)
}

private struct PlaybackTimeline:View {
  let p:Player
  @AppStorage("showRemaining") var remaining=false
  @Environment(\.accessibilityReduceMotion) var reduced
  var body:some View {
    TimelineView(.animation(minimumInterval:reduced ? 0.1:p.lyricInterval,paused:!p.playing)) { _ in
      let length=max(0,p.duration)
      let position=min(length,max(0,p.playbackPosition))
      let width:CGFloat=length>=3600 ? 62:42
      HStack(spacing:8) {
        Button {remaining.toggle()} label:{
          Text(remaining ? "−"+timestamp(length-position):timestamp(position))
            .frame(width:width,alignment:.trailing)
        }.help("Toggle elapsed or remaining time")
        Scrubber(value:position,total:length,label:"Position",commit:p.seek,
          audioURL:p.source=="Local" && p.tracks.indices.contains(p.index) ? p.tracks[p.index]:nil,
          waveformTint:Color(rgb:p.accent))
          .disabled(length<=0)
        Text(length>0 ? timestamp(length):"–:––").frame(width:width,alignment:.leading)
      }.font(.system(size:11,weight:.semibold).monospacedDigit())
        .foregroundStyle(.white.opacity(0.85)).tint(Color(rgb:p.accent))
        .transaction{$0.animation=nil}
    }.frame(height:28)
  }
}

struct Scrubber: View {
  @AppStorage("seekHandle") private var persistent=false
  let value: Double
  let total: Double
  let label: String
  let commit: (Double) -> Void
  var audioURL:URL?=nil
  var waveformTint:Color = .accentColor
  @AppStorage("waveform") private var waveform=false
  @State private var peaks=[CGFloat]()
  private var target:URL? {waveform ? audioURL:nil}
  @State private var preview: Double?
  @State private var hoveredPosition:Double?
  @State private var hover = false
  var body: some View {
    GeometryReader { geo in
      let w = max(1, geo.size.width)
      let fraction = min(1, max(0, (preview ?? value) / max(total, 0.001)))
      ZStack(alignment: .leading) {
        if peaks.isEmpty {
          Capsule().fill(.white.opacity(0.21))
          Capsule().fill(.tint).frame(width:w*fraction)
        } else {
          Canvas { ctx,size in
            let step=size.width/CGFloat(peaks.count)
            for (i,v) in peaks.enumerated() {
              let h=max(2,v*18),x=CGFloat(i)*step
              ctx.fill(Path(roundedRect:CGRect(x:x,y:(size.height-h)/2,width:max(1,step-1),height:h),cornerRadius:1),
                       with:.color(x<size.width*fraction ? waveformTint:.white.opacity(0.45)))
            }
          }.frame(height:20)
        }
        if hover || preview != nil || (persistent && label=="Position") {
          Circle().fill(.white).frame(width: 11, height: 11).offset(x: fraction * (w - 11))
        }
      }.frame(height: hover ? 5 : (label == "Position" ? 2 : 5)).frame(height: 28).contentShape(
        Rectangle()
      )
      .task(id:target) {
        peaks=[]
        guard let target else{return}
        let job=Task.detached(priority:.utility){LocalPeaks.read(target)}
        let result=await withTaskCancellationHandler(operation:{await job.value},onCancel:{job.cancel()})
        if !Task.isCancelled {peaks=result}
      }
      .overlay(alignment:.topLeading) {
        if label=="Position",total>0,let t=preview ?? hoveredPosition {
          Text(timestamp(t)).font(.caption.monospacedDigit().weight(.semibold))
            .foregroundStyle(.white).frame(width:66,height:24)
            .background(.black.opacity(0.84),in:Capsule())
            .offset(x:max(0,min(w-66,w*t/total-33)),y:-20)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
      }
      .onContinuousHover { phase in
        switch phase {
        case .active(let point):
          hover=true
          if label=="Position" {hoveredPosition=total*max(0,min(1,point.x/w))}
        case .ended: hover=false;hoveredPosition=nil
        }
      }
      .gesture(
        DragGesture(minimumDistance: 0).onChanged { v in
          preview = total * min(1, max(0, v.location.x / w))
        }.onEnded { v in
          preview = nil
          commit(total * min(1, max(0, v.location.x / w)))
        })
    }.frame(height: 28).accessibilityElement().accessibilityLabel(label)
      .accessibilityValue("\(Int(value)) of \(Int(total))")
      .accessibilityAdjustableAction { dir in
        commit(max(0, min(total, value + (dir == .increment ? 5 : -5))))
      }
  }
}

struct Transport: View {
  let p: Player
  var mini = false
  @State private var loading=false

  var body: some View {
    HStack(spacing: mini ? 14 : 18) {
      if !mini {
        Button(p.smartMix && p.streaming ? "Smart Shuffle":"Shuffle", systemImage: "shuffle") { p.cycleShuffle() }
          .overlay(alignment:.topTrailing){if p.streaming && p.smartMix {Image(systemName:"sparkles").font(.system(size:9)).offset(x:6,y:-6).allowsHitTesting(false)}}
          .disabled(p.source == "Preview").frame(width: 24).opacity(p.shuffle ? 1 : 0.8).help(
            "Shuffle"
          ).background {
            if p.shuffle { Circle().fill(.white.opacity(0.19)).frame(width: 32, height: 32) }
          }
      }
      Button("Previous", systemImage: p.source == "Preview" ? "gobackward.5" : "backward.end") {
        if p.source == "Preview" { p.seek(p.time - 5) } else { p.control(.previous) }
      }.help(p.source == "Preview" ? "Back 5 seconds" : "Previous track")
      Button {
        p.control(.toggle)
      } label: {
        Group {
          if p.connecting && loading {
            ProgressView().controlSize(.small).environment(\.colorScheme,.light)
          } else {
            Image(systemName: p.playing || p.connecting ? "pause.fill" : "play.fill")
          }
        }.font(
          .system(size: mini ? 15 : 20, weight: .bold)
        )
        .contentTransition(.symbolEffect(.replace)).foregroundStyle(.black.opacity(0.9))
        .frame(width: mini ? 34 : 46, height: mini ? 34 : 46).background(.white, in: Circle())
      }.task(id:p.connecting ? p.selectionID:nil) {
        loading=false
        if p.connecting {
          try? await Task.sleep(for:.milliseconds(190))
          if !Task.isCancelled { loading=true }
        }
      }.keyboardShortcut(.space, modifiers: []).accessibilityLabel(p.connecting ? "Pause loading track" : p.playing ? "Pause" : "Play")
      Button("Next", systemImage: p.source == "Preview" ? "goforward.5" : "forward.end") {
        if p.source == "Preview" { p.seek(p.time + 5) } else { p.control(.next) }
      }.help(p.source == "Preview" ? "Forward 5 seconds" : "Next track")
        .disabled(p.streaming && p.nextTrack == nil && !p.loop && !p.autoplay)
        .disabled(p.source == "Local" && !p.loop && !p.shuffle && p.index + 1 >= p.tracks.count)
      if !mini {
        Button("Repeat", systemImage: p.repeatOne ? "repeat.1" : "repeat") { p.cycleRepeat() }
          .help(p.repeatOne ? "Repeat One" : p.loop ? "Repeat All" : "Repeat Off")
          .accessibilityValue(p.repeatOne ? "One" : p.loop ? "All" : "Off")
          .frame(width: 24).opacity(p.loop ? 1 : 0.8).background {
            if p.loop { Circle().fill(.white.opacity(0.19)).frame(width: 32, height: 32) }
          }
      }
    }.buttonStyle(.plain).labelStyle(.iconOnly).font(
      .system(size: mini ? 14 : 16, weight: .semibold))
  }
}

struct Options: View {
  let editLyrics:()->Void
  @Bindable var p: Player
  @AppStorage("look") var look = Look.original
  @AppStorage("brightness") var brightness = 0.78
  @AppStorage("motion") var motion = true
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Appearance").font(.headline)
      Picker("Style", selection: $look) {
        ForEach(Look.allCases, id: \.self) { Text($0 == .soft ? "Soft" : $0.rawValue) }
      }
      Slider(value: $brightness, in: 0.3...1) { Text("Brightness") }
      Toggle("Animate waves and album colours", isOn: $motion)
      Divider()
      Text("Lyrics").font(.headline)
      LyricsStyleButton(open:editLyrics)
      Toggle("Online lyric lookup", isOn: $p.online)
      Toggle("Also search Unison", isOn: $p.unison).disabled(!p.online)
      Toggle("Better Lyrics",isOn:$p.betterLyrics).disabled(!p.online)
      Text("Enabled online services receive song details for this track and upcoming songs. Unison also receives the video ID.").font(.caption)
        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      if p.info != nil {
        HStack {
          Stepper(
            "Timing  \(p.offset, specifier:"%+.1f") s", onIncrement: { p.adjust(p.offset + 0.1) },
            onDecrement: { p.adjust(p.offset - 0.1) })
          Button("Reset") { p.adjust(0) }
        }.monospacedDigit()
        if p.source != "Preview" { Button("Import LRC or TTML…", action: p.importLyrics) }
      }
    }.toggleStyle(.switch).controlSize(.small).padding(20).frame(width: 300)
  }
}

struct LyricFooter: View {
  let p: Player
  @State private var finder = false
  var body: some View {
    HStack(spacing: 10) {
      if let url = p.sheet.sourceURL {
        Link(p.sheet.credit, destination: url)
        if let profile = p.sheet.authorURL {
          Link("Submitted by " + p.sheet.author, destination: profile)
        }
      } else {
        Text(p.sheet.credit)
      }
      if p.sheet.quality > 0 {
        Text("·")
        Text(p.sheet.timingLabel)
      }
      if p.streaming && (p.online || p.pinnedLyrics) {
        if p.alternatives.count > 1 && !p.pinnedLyrics {
          Menu("Source") {
            ForEach(p.alternatives.indices, id: \.self) { i in
              let option = p.alternatives[i]
              Button(option.credit + " · " + option.timingLabel) { p.rememberLyrics(option) }
            }
          }.fixedSize()
        }
        if p.pinnedLyrics {
          Button("Use automatic",action:p.search).buttonStyle(.glass).controlSize(.small)
        } else {
          Button("Refresh lyrics",systemImage:"arrow.clockwise",action:p.search)
            .labelStyle(.iconOnly).buttonStyle(.glass).controlSize(.small)
            .disabled(p.findingLyrics).help("Refresh lyrics")
        }
        if p.online {Button("Find lyrics", systemImage: "magnifyingglass") { finder = true }
          .buttonStyle(.glass).controlSize(.small)
          .sheet(isPresented: $finder) {
            if let song = p.info { LyricFinder(p:p,song:song).id(p.selectionID) }
          }}
      }
    }.font(.caption.weight(.medium)).foregroundStyle(.secondary).tint(.white).lineLimit(1)
  }
}

struct LyricFinder: View {
  let p: Player
  let song: SongInfo
  @Environment(\.dismiss) var dismiss
  @State private var title = ""
  @State private var artist = ""
  @State private var items = [Recording]()
  @State private var message = ""
  @State private var job: Task<Void, Never>?
  func run() {
    job?.cancel()
    items = []
    message = "Searching…"
    job = Task {
      do {
        let query=SongInfo(title:title,artist:artist,album:song.album,duration:song.duration)
        let result=try await Catalog.matches(query,manual:true)
        guard !Task.isCancelled else { return }
        items = result.filter { $0.sheet.valid(for:song) }.sorted {
          abs(($0.duration ?? 0) - song.duration) < abs(($1.duration ?? 0) - song.duration)
        }
        message = items.isEmpty ? "No results. Try a shorter title or leave the artist blank." : ""
      } catch { if !Task.isCancelled { message = "Couldn’t reach LRCLIB. Try again." } }
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("Find lyrics").font(.title2.bold())
        Spacer()
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      Text("LRCLIB · Choose the same recording and version. Your choice is saved for this song.")
        .foregroundStyle(.secondary)
      HStack {
        TextField("Song title", text: $title)
        TextField("Artist", text: $artist)
        Button("Search", action: run).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
          .keyboardShortcut(.defaultAction)
      }
      if !message.isEmpty { Text(message) }
      ScrollView {
        LazyVStack(alignment: .leading) {
          ForEach(items) { item in
            Button {
              if p.info==song {
                var match=item.sheet
                match.approximate=item.score(for:song)==nil || abs((item.duration ?? 0)-song.duration)>3.5
                p.rememberLyrics(match)
              }
              dismiss()
            } label: {
              HStack {
                VStack(alignment: .leading) {
                  Text(item.trackName).bold()
                  Text(item.artistName + " · " + (item.albumName ?? "")).foregroundStyle(.secondary)
                }
                Spacer()
                Text(item.score(for:song) == nil ? "Check version":item.sheet.timingLabel)
                Text("\(Int(item.duration ?? 0))s").monospacedDigit()
              }.lineLimit(1).padding(10).background(
                .white.opacity(0.06), in: .rect(cornerRadius: 12))
            }.buttonStyle(.plain)
          }
        }
      }
    }.padding(24).frame(width: 580, height: 420)
      .onAppear {
        title = song.bareTitle
        artist = song.lead
        run()
      }.onDisappear { job?.cancel() }
  }
}

private struct GuardedHeart: View {
  let title: String
  let tint: Color
  let remove: () -> Void
  @State private var confirm = false
  @State private var held = false

  var body: some View {
    Button {
      if !held { confirm = true }
    } label: {
      Image(systemName:"heart.fill").foregroundStyle(tint)
    }
    .simultaneousGesture(LongPressGesture(minimumDuration:0.8).onEnded { _ in
      held = true
      confirm = false
      remove()
    })
    .help("Hold to remove from Liked Songs, or click to confirm")
    .accessibilityLabel("Unlike " + title)
    .alert("Remove from Liked Songs?", isPresented:$confirm) {
      Button("Cancel",role:.cancel) {}
      Button("Remove",role:.destructive,action:remove)
    } message: { Text(title) }
  }
}

struct TrackActions: View {
  let p: Player
  let song: SongInfo
  let compact: Bool
  private var rating: Int { p.rating }
  let art:Namespace.ID
  let open:()->Void
  @State private var hover = false
  @Environment(\.accessibilityReduceMotion) var reduced
  var body: some View {
    HStack(spacing: 10) {
      HStack(spacing:10) {
        Button(action:open) {
          Sleeve(p: p).frame(width: 52, height: 52).clipShape(.rect(cornerRadius: 8))
            .overlay {
              if hover {
                Image(systemName:"arrow.up.left.and.arrow.down.right")
                  .font(.system(size:14,weight:.bold)).frame(width:52,height:52)
                  .background(.black.opacity(0.35),in:.rect(cornerRadius:8))
              }
            }.scaleEffect(hover && !reduced ? 1.05 : 1)
            .background {
              if !p.browser.now && !reduced {
                Sleeve(p:p).matchedGeometryEffect(id:"cover",in:art).frame(width:52,height:52).clipShape(.rect(cornerRadius:8))
              }
            }
        }.buttonStyle(.plain).help("Show Now Playing").accessibilityLabel("Show Now Playing, " + song.title)
        VStack(alignment:.leading,spacing:3) {
          Button(action:open) {
            Text(song.title).font(.system(size:14,weight:.semibold))
              .frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
          }.buttonStyle(.plain).help("Show Now Playing")
          HStack(spacing:4) {
            PlaybackCredit(p:p,song:song)
            if !compact && !song.album.isEmpty {
              Text("•")
              PlaybackCredit(p:p,song:song,album:true)
            }
          }.foregroundStyle(.secondary).font(.system(size:12))
        }.lineLimit(1).frame(minWidth:48,maxWidth:.infinity,alignment:.leading)
      }
        .background(.white.opacity(hover ? 0.07:0),in:.rect(cornerRadius:10))
        .onHover { over in
          if over && !hover { NSCursor.pointingHand.push() }
          if !over && hover { NSCursor.pop() }
          hover = over
        }
        .onDisappear { if hover { NSCursor.pop(); hover = false } }
        .animation(reduced ? nil:.easeOut(duration:0.16),value:hover)
      if rating == 1 {
        let identity = p.uri ?? song.key
        GuardedHeart(title:song.title,tint:Color(rgb:p.accent)) {
          guard (p.uri ?? p.info?.key) == identity, p.rating == 1 else { return }
          p.rate(0)
        }.id(identity)
      } else {
        Button { p.rate(1) } label: {
          Image(systemName:"heart").foregroundStyle(.white)
        }.help("Like in Scarrlett").accessibilityLabel("Like in Scarrlett").accessibilityValue("Off")
      }
      if !compact {
        Button {
          p.rate(rating == -1 ? 0 : -1)
        } label: {
          Image(systemName: rating == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
        }.help("Dislike in Scarrlett").accessibilityLabel("Dislike in Scarrlett")
          .accessibilityValue(
            rating == -1 ? "On" : "Off")
      }
      if let failed=p.failedDislike,failed == (p.uri ?? song.key) {
        Button("Retry dislike"){p.rate(-1)}.help("Couldn’t save. Try again.")
      }
      Menu {
        if compact {
          Button(
            rating == -1 ? "Undo dislike" : "Dislike in Scarrlett", systemImage: "hand.thumbsdown"
          ) { p.rate(rating == -1 ? 0 : -1) }
        }
        if let current=p.current {PlaylistAction(player:p,track:current)}
        Button("Copy title and artist") {
          let board = NSPasteboard.general
          board.clearContents()
          board.setString(song.title + " — " + song.artist, forType: .string)
        }
        Button("Restart track") { p.seek(0) }.disabled(p.duration <= 0)
        Button("Stop",action:p.stop)
        if p.source != "Preview" { Button("Import lyrics…", action: p.importLyrics) }
        Divider()
        Text(p.library.owner==nil ? "Ratings are saved on this Mac":"Ratings sync with your Scarrlett account")
      } label: {
        Image(systemName: "ellipsis").rotationEffect(.degrees(90)).frame(width: 18, height: 26)
      }
      .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().help("Track options")
    }.buttonStyle(.plain).font(.system(size: 17))
  }
}

struct PlayBar: View {
  let p: Player
  @Binding var lyrics: Bool
  @Binding var focus: Bool
  @Binding var queue: Bool
  let art:Namespace.ID
  let open:()->Void
  @State private var showVolume = false
  @State private var outputs = false

  @State private var beforeMute = [String: Int]()
  @AppStorage("showRemaining") var remaining = false
  @Environment(\.openWindow) var openWindow
  @Environment(\.accessibilityReduceMotion) var reduce
  func stamp(_ t: Double) -> String { String(format: "%d:%02d", Int(t) / 60, Int(t) % 60) }
  var clock: some View {
    Button {
      remaining.toggle()
    } label: {
      Text(
        (remaining ? "−" + stamp(max(0, p.duration - p.time)) : stamp(p.time)) + " / "
          + stamp(p.duration)
      )
      .font(.system(size: 12, weight: .medium)).monospacedDigit().fixedSize()
    }.help("Toggle elapsed or remaining time")
  }
  var volume: some View {
    HStack(spacing: 6) {
      Button {
        if p.volume > 0 {
          beforeMute[p.source] = p.volume
          p.control(.volume(0))
        } else {
          p.control(.volume(beforeMute[p.source] ?? 50))
        }
      } label: {
        Image(systemName: p.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill").frame(
          width: 22)
      }
      .accessibilityLabel(p.volume == 0 ? "Unmute" : "Mute").help(p.volume == 0 ? "Unmute" : "Mute")
      Scrubber(value: Double(p.volume), total: 100, label: "Volume") {
        p.control(.volume(Int($0.rounded())))
      }.frame(width: 76)
    }
  }
  var navigation: some View {
    HStack(spacing: 18) {
      Button("Audio output", systemImage: "hifispeaker.and.homepod") { outputs.toggle() }.help(
        "Audio output"
      ).popover(isPresented: $outputs) { OutputList(p: p) }
      Button("Lyrics", systemImage: lyrics ? "mic.fill" : "mic") {
        withAnimation(reduce ? nil : .smooth) { if p.browser.now { lyrics.toggle() } else { lyrics = true; open() } }
      }.keyboardShortcut("l").help("Show or hide lyrics").accessibilityValue(lyrics ? "On" : "Off")
      Button("Queue", systemImage: queue ? "sidebar.right" : "music.note.list") {
        withAnimation(reduce ? nil : .smooth) { queue.toggle() }
      }.help("Show or hide queue").keyboardShortcut("u").accessibilityValue(queue ? "On" : "Off")
      Button("Mini player", systemImage: "pip") { openWindow(id: "mini") }.help("Mini player")
      Button(
        focus ? "Restore navigation" : "Expand player",
        systemImage: focus ? "chevron.down" : "chevron.up"
      ) {
        withAnimation(reduce ? nil : .smooth) { focus.toggle() }
      }.help(focus ? "Restore navigation" : "Expand player")
    }.labelStyle(.iconOnly)
  }
  var compactVolume: some View {
    Button {
      showVolume.toggle()
    } label: {
      Image(systemName: p.volume == 0 ? "speaker.slash" : "speaker.wave.2")
        .frame(width: 26, height: 30).contentShape(Rectangle())
    }.help("Volume and mute").accessibilityLabel("Volume and mute")
      .popover(isPresented: $showVolume) {
        VStack(spacing: 8) {
          volume
          clock
        }.padding(16).buttonStyle(.plain)
      }
  }

  var body: some View {
    GeometryReader { bounds in
      let width = bounds.size.width
      let compact = width < 1000
      let wing = (width - 244) / 2
      if let song = p.info {
        HStack(spacing: 0) {
          TrackActions(p:p,song:song,compact:compact,art:art,open:open).id(song)
            .frame(maxWidth: compact ? 278 : 410)
            .frame(width: wing, alignment: .leading)
          Transport(p: p).frame(width: 244)
          HStack(spacing: compact ? 16 : 12) {
            if compact {
              compactVolume
            } else {
              volume
            }
            navigation
          }.fixedSize().frame(width: wing, alignment: .trailing)
        }.frame(width: width, height: 54)
      }
    }.frame(height: 54)
      .padding(.horizontal, 16).padding(.top, 23).padding(.bottom, 8)
      .background(.black.opacity(0.24), in: .rect(cornerRadius: 26))
      .scarrlettGlass(26)
      .overlay(alignment: .top) {
        PlaybackTimeline(p:p).id(p.selectionID).padding(.horizontal,15)

      }
      .buttonStyle(.plain).font(.system(size: 16, weight: .medium))
      .onChange(of: p.source) {

        showVolume = false
      }
  }
}

@MainActor enum OutputPins {
  static func uid(_ device:AudioDeviceID)->String? {
    var address=AudioObjectPropertyAddress(mSelector:kAudioDevicePropertyDeviceUID,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
    var value:Unmanaged<CFString>?
    var size=UInt32(MemoryLayout.size(ofValue:value))
    guard AudioObjectGetPropertyData(device,&address,0,nil,&size,&value)==0,let value else{return nil}
    return value.takeRetainedValue() as String
  }
  static func toggle(_ d:UserDefaults) {
    let system=AudioObjectID(kAudioObjectSystemObject)
    var key=AudioObjectPropertyAddress(mSelector:kAudioHardwarePropertyDefaultOutputDevice,mScope:kAudioObjectPropertyScopeGlobal,mElement:kAudioObjectPropertyElementMain)
    var current:AudioDeviceID=0
    var size:UInt32=4
    guard AudioObjectGetPropertyData(system,&key,0,nil,&size,&current)==0,
          let a=d.string(forKey:"outputA"),let b=d.string(forKey:"outputB"),a != b,!a.isEmpty,!b.isEmpty else {NSSound.beep();return}
    let target=uid(current)==a ? b:a
    var property=key
    property.mSelector=kAudioHardwarePropertyDevices
    guard AudioObjectGetPropertyDataSize(system,&property,0,nil,&size)==0,size>0 else{return}
    var ids=[AudioDeviceID](repeating:0,count:Int(size)/4)
    guard AudioObjectGetPropertyData(system,&property,0,nil,&size,&ids)==0,
      var id=ids.first(where:{uid($0)==target}),
      AudioObjectSetPropertyData(system,&key,0,nil,4,&id)==0 else{NSSound.beep();return}
  }
}

struct OutputList: View {
  @AppStorage("outputA") private var first=""
  @AppStorage("outputB") private var second=""
  private func pin(_ title:String,_ value:Binding<String>)->some View {
    Picker(title,selection:value) {
      Text("None").tag("")
      if !value.wrappedValue.isEmpty && !devices.keys.contains(where:{OutputPins.uid($0)==value.wrappedValue}) {
        Text("Disconnected").tag(value.wrappedValue)
      }
      ForEach(devices.keys.sorted(),id:\.self){id in
        if let uid=OutputPins.uid(id){Text(devices[id] ?? "Output").tag(uid)}
      }
    }
  }
  let p: Player
  @State private var devices = [AudioDeviceID: String]()
  @State private var selected: AudioDeviceID = 0
  @State private var failure = false
  private let system = AudioObjectID(kAudioObjectSystemObject)
  private func address(
    _ selector: AudioObjectPropertySelector,
    _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
  ) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
      mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }
  func refresh() {
    var key = address(kAudioHardwarePropertyDevices)
    var count: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(system, &key, 0, nil, &count) == 0 else {
      failure = true
      return
    }
    var ids = [AudioDeviceID](repeating: 0, count: Int(count) / 4)
    guard AudioObjectGetPropertyData(system, &key, 0, nil, &count, &ids) == 0 else {
      failure = true
      return
    }
    var result = [AudioDeviceID: String]()
    for id in ids {
      var streams = address(kAudioDevicePropertyStreams, kAudioObjectPropertyScopeOutput)
      guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &count) == 0, count > 0 else {
        continue
      }
      var name: Unmanaged<CFString>?
      var label = address(kAudioObjectPropertyName)
      count = UInt32(MemoryLayout.size(ofValue: name))
      if AudioObjectGetPropertyData(id, &label, 0, nil, &count, &name) == 0, let name {
        result[id] = name.takeRetainedValue() as String
      }
    }
    devices = result
    key = address(kAudioHardwarePropertyDefaultOutputDevice)
    var output: AudioDeviceID = 0
    count = 4
    if AudioObjectGetPropertyData(system, &key, 0, nil, &count, &output) == 0 { selected = output }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      DisclosureGroup("Speed and effects"){ListeningEffectsPanel(p:p)}
      Text("Mac audio output").font(.headline)
      Text("Changes the default output for this Mac.").font(.caption).foregroundStyle(.secondary)
      ForEach(devices.keys.sorted(), id: \.self) { id in
        Button {
          var output = id
          var key = address(kAudioHardwarePropertyDefaultOutputDevice)
          failure = AudioObjectSetPropertyData(system, &key, 0, nil, 4, &output) != 0
          refresh()
        } label: {
          HStack {
            Text(devices[id] ?? "")
            Spacer()
            if selected == id { Image(systemName: "checkmark") }
          }.contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
      DisclosureGroup("Pinned outputs · ⌥⌘O") {
        pin("A",$first)
        pin("B",$second)
        Button("Switch Mac output"){OutputPins.toggle(p.library.defaults);refresh()}.disabled(first.isEmpty || second.isEmpty || first==second)
      }
      if failure { Text("Couldn’t change the Mac output.").foregroundStyle(.orange) }
    }.labelStyle(.titleOnly).font(.body).padding(18).frame(width: 290)
      .task {
        while !Task.isCancelled {
          refresh()
          try? await Task.sleep(for: .seconds(2))
        }
      }
  }
}

struct LikedSongs: View {
  @AppStorage("browseCovers143") var covers=false
  @State private var selected:String?
  let p: Player
  let query: String
  let compact: Bool
  var body: some View {
    let songs = p.likes.items
    let matches = songs.filter {
      query.isEmpty
        || [$0.song.title, $0.song.artist, $0.song.album, $0.source].joined(separator: " ")
          .localizedCaseInsensitiveContains(query)
    }
    if matches.isEmpty {
      ContentUnavailableView(
        songs.isEmpty ? "No liked songs yet" : "No matching songs",
        systemImage: songs.isEmpty ? "heart" : "magnifyingglass",
        description: Text(
          songs.isEmpty
            ? "Click the heart in the playback bar to save a song here."
            : "Try a different title or artist.")
      ).frame(maxWidth: .infinity, maxHeight: .infinity)
    } else {
      HStack {Text("Songs").font(.headline);Spacer();BrowseModeButton()}
      if covers {
        SleeveBrowser(p:p,cards:matches.map(MusicCard.recording),selection:$selected){card in
          if let track=card.track {p.revisit(track)}
        }
      }
      ScrollViewReader { reader in
      ScrollView {
        LazyVStack(spacing: 6) {
          ForEach(matches) { item in
            let current = p.streaming && item.source == "YouTube Music" ? p.uri == item.uri : p.info?.key == item.id
            let search = item.file == nil && item.source != "Preview" && item.source != "YouTube Music"
            HStack(spacing: compact ? 6 : 15) {
              Button {
                if covers {selected=item.id} else {p.revisit(item)}
              } label: {
                HStack(spacing: compact ? 10 : 16) {
                  SavedCover(p: p, item: item)
                  VStack(alignment: .leading, spacing: 4) {
                    Text(item.song.title).font(.headline)
                    Text(item.song.artist).foregroundStyle(.secondary)
                  }
                  Spacer(minLength: 0)
                  if !compact { Text(search ? "Find recording" : item.source).foregroundStyle(.secondary) }
                  if !compact, item.song.duration > 0 { Text(
                    String(
                      format: "%d:%02d", Int(item.song.duration) / 60,
                      Int(item.song.duration) % 60)
                  ).monospacedDigit().frame(width: 55) }
                }.lineLimit(1).contentShape(Rectangle())
              }.help(covers ? "Select cover" : current ? "Now playing" : search ? "Find in YouTube Music" : "Play song")
              if covers {
                Button("Play "+item.song.title,systemImage:"play.fill"){p.revisit(item)}.labelStyle(.iconOnly)
              }
              if let recording = SavedRecording(item) {
                Button("Add to Playlist", systemImage:"text.badge.plus") {
                  p.addSelection = [recording]
                }.labelStyle(.iconOnly).help("Add to Playlist")
              }
              if p.streaming, item.source == "YouTube Music", !current
              {
                let added = p.upcoming.contains { $0.queueID == item.queueID }
                Button(
                  added ? "Queued" : "Add to queue",
                  systemImage: added ? "checkmark" : "text.append"
                ) { p.enqueue(item) }.labelStyle(.iconOnly).disabled(added).help(
                  "Add to Scarrlett queue")
              }
              GuardedHeart(title:item.song.title,tint:Color(rgb:p.accent)) {
                p.likes.remove(item)
              }.padding(6)
            }.contextMenu{PlaylistAction(player:p,track:item)}.buttonStyle(.plain).padding(.horizontal, 14).padding(.vertical, 10)
              .background(.white.opacity(current ? 0.15 : 0.055), in: .rect(cornerRadius: 16))
              .background(Color(rgb:p.accent).opacity(covers && selected==item.id ? 0.17:0),in:.rect(cornerRadius:16))
              .id(item.id)

          }
        }
      }.onChange(of:selected){_,id in if covers,let id {reader.scrollTo(id,anchor:.center)}}
      }
    }
  }
}

struct SavedCover: View {
  let p: Player
  let item: LikedTrack
  @State private var local:NSImage?
  var body: some View {
    ZStack {
      if item.source == "Preview" {
        Dusk()
      } else if let image = local ?? (p.info?.key == item.id ? p.cover : nil)
      {
        Image(nsImage: image).resizable().scaledToFill()
      } else if item.image != nil {
        CoverThumb(path:item.image,size:48)
      } else {
        Color.white.opacity(0.1)
        Image(systemName: "music.note")
      }
    }.frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 8))
    .onDisappear {local=nil}.task(id:item.id) {
      local=nil
      let url=p.likes.artwork(item.song)
      let result=await Task.detached(priority:.utility) {
        guard let data=try? Data(contentsOf:url) else { return nil as DecodedArt? }
        return DecodedArt.decode(data,limit:112)
      }.value
      if let result,!Task.isCancelled { local=NSImage(cgImage:result.image,size:.zero) }
    }
  }
}

enum LocalPeaks {
  static func read(_ url:URL)->[CGFloat] {
    guard let file=try? AVAudioFile(forReading:url),file.length>0,
          let buffer=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:8192) else{return []}
    var bins=[CGFloat](repeating:0,count:176)
    let frames=file.length
    while file.framePosition<frames {
      let start=file.framePosition
      guard !Task.isCancelled,(try? file.read(into:buffer)) != nil,buffer.frameLength>0,
            let data=buffer.floatChannelData else{return []}
      for i in stride(from:0,to:Int(buffer.frameLength),by:4) {
        let bin=min(175,Int((start+Int64(i))*176/frames))
        for channel in 0..<Int(buffer.format.channelCount) {
          bins[bin]=max(bins[bin],CGFloat(abs(data[channel][i])))
        }
      }
    }
    guard let peak=bins.max(),peak>0 else{return []}
    return bins.map{sqrt($0/peak)}
  }
}
