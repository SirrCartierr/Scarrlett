import AppKit
import MediaPlayer

// One remote command owner for all windows and account changes.
@MainActor final class SystemPlayback {
  static let shared=SystemPlayback()
  enum Action:Sendable {case play,pause,toggle,previous,next,seek(Double)}
  private weak var player:Player?
  private var targets=[(MPRemoteCommand,Any)]()
  private var currentID:UUID?
  private var lastRate=0.0,lastTime=0.0,lastDuration=0.0
  private var lastUpdate=Date.distantPast
  private var lastCover:NSImage?
  private var lastLine:String?
  private var artwork:MPMediaItemArtwork?
  private var lastSong:SongInfo?
  private var publishing=false
  private var forceRefresh=false
  private let center=MPNowPlayingInfoCenter.default()
  private let commands=MPRemoteCommandCenter.shared()

  func woke(_ p:Player) {if p === player {forceRefresh=true}}
  func bind(_ next:Player) {
    guard player !== next else{return}
    clear()
    player=next
  }
  private func clear() {
    for (command,target) in targets {command.removeTarget(target)}
    targets.removeAll()
    if publishing {center.playbackState = .stopped;center.nowPlayingInfo=nil}
    publishing=false;currentID=nil;lastCover=nil;lastLine=nil;artwork=nil;lastSong=nil
  }
  static func dispatch(_ action:Action,to p:Player) {
    guard p.info != nil else{return}
    switch action {
    case .play: if !p.intendsPlayback {p.control(.toggle)}
    case .pause: if p.intendsPlayback {p.control(.toggle)}
    case .toggle:p.control(.toggle)
    case .previous:p.control(.previous)
    case .next:p.control(.next)
    case .seek(let seconds):if seconds.isFinite && p.duration>0 {p.seek(seconds)}
    }
  }
  private func register(_ command:MPRemoteCommand,_ action:Action) {
    let target=command.addTarget { @Sendable [weak self] event in
      let input:Action
      if let position=event as? MPChangePlaybackPositionCommandEvent {input = .seek(position.positionTime)}
      else {input=action}
      Task { @MainActor [weak self] in
        guard let self,let p=self.player,self.publishing else{return}
        Self.dispatch(input,to:p)
        self.forceRefresh=true
      }
      return .success
    }
    targets.append((command,target))
  }
  private func install() {
    register(commands.playCommand,.play)
    register(commands.pauseCommand,.pause)
    register(commands.togglePlayPauseCommand,.toggle)
    register(commands.nextTrackCommand,.next)
    register(commands.previousTrackCommand,.previous)
    register(commands.changePlaybackPositionCommand,.seek(0))
  }

  static func lyric(_ p:Player,enabled:Bool)->String? {
    guard enabled,let i=p.active,p.sheet.lines.indices.contains(i) else{return nil}
    let line=p.sheet.lines[i]
    if let end=line.finish,p.lyricTime>=end {return nil}
    let words=line.words.trimmingCharacters(in:.whitespacesAndNewlines)
    return words.isEmpty ? nil:String(words.prefix(180))
  }

  func update(_ p:Player) {
    guard p === player else{return}
    let defaults=p.library.defaults
    guard let song=p.info,defaults.object(forKey:"systemPlayback") as? Bool != false else {
      if publishing {clear()}
      return
    }
    // Do not claim the system transport for a restored, unplayed queue.
    guard publishing || p.playing else{return}
    let line=Self.lyric(p,enabled:defaults.bool(forKey:"systemLyricArt"))
    let now=Date(),rate=p.systemRate
    let time=p.time.isFinite ? max(0,p.time):0
    let duration=p.duration.isFinite ? max(0,p.duration):0
    let changed=currentID != p.selectionID
    let redraw=changed || lastCover !== p.cover || line != lastLine
    let drift=abs(time-(lastTime+now.timeIntervalSince(lastUpdate)*lastRate))
    guard forceRefresh || redraw || rate != lastRate || song != lastSong || duration != lastDuration || drift>0.85 else{return}
    if !publishing {install();publishing=true}
    if redraw {
      artwork=Self.makeArtwork(p.cover,line:line)
      lastCover=p.cover;lastLine=line
    }
    commands.changePlaybackPositionCommand.isEnabled=duration>0
    commands.nextTrackCommand.isEnabled=p.streaming || p.tracks.count>1
    commands.previousTrackCommand.isEnabled=true
    var data:[String:Any]=[MPMediaItemPropertyTitle:song.title,MPMediaItemPropertyArtist:song.artist,
      MPMediaItemPropertyAlbumTitle:song.album,MPNowPlayingInfoPropertyElapsedPlaybackTime:time,
      MPNowPlayingInfoPropertyPlaybackRate:rate]
    if duration>0 {data[MPMediaItemPropertyPlaybackDuration]=duration}
    if let artwork {data[MPMediaItemPropertyArtwork]=artwork}
    center.nowPlayingInfo=data
    if changed || lastRate != rate || forceRefresh {center.playbackState=p.playing ? .playing:.paused}
    lastRate=rate;lastTime=time;lastUpdate=now;currentID=p.selectionID
    lastDuration=duration;lastSong=song;forceRefresh=false
  }
  // The system owns the lock screen. Only the optional media image contains text.
  static func makeArtwork(_ cover:NSImage?,line:String?)->MPMediaItemArtwork? {
    guard cover != nil || line != nil else{return nil}
    let size=NSSize(width:512,height:512)
    let image=NSImage(size:size)
    image.lockFocus()
    let rect=NSRect(origin:.zero,size:size)
    NSColor.black.setFill();rect.fill()
    if let cover {
      let side=min(cover.size.width,cover.size.height)
      cover.draw(in:rect,from:NSRect(x:(cover.size.width-side)/2,y:(cover.size.height-side)/2,width:side,height:side),operation:.sourceOver,fraction:1)
    }
    if let line {
      NSColor.black.withAlphaComponent(0.63).setFill();rect.fill()
      let style=NSMutableParagraphStyle()
      style.alignment = .center
      style.lineBreakMode = .byWordWrapping
      let text=NSAttributedString(string:line,attributes:[.font:NSFont.systemFont(ofSize:line.count>65 ? 34:46,weight:.semibold),.foregroundColor:NSColor.white,.paragraphStyle:style])
      let h=min(448,ceil(text.boundingRect(with:NSSize(width:448,height:1000),options:.usesLineFragmentOrigin).height)+4)
      text.draw(with:NSRect(x:32,y:(512-h)/2,width:448,height:h),options:[.usesLineFragmentOrigin,.truncatesLastVisibleLine])
    }
    image.unlockFocus()
    guard let bytes=image.tiffRepresentation else{return nil}
    return MPMediaItemArtwork(boundsSize:size) { @Sendable requested in
      let copy=NSImage(data:bytes) ?? NSImage(size:size)
      if requested.width>0 && requested.height>0 {copy.size=requested}
      return copy
    }
  }
}
