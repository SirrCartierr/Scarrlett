import AVFoundation
import SwiftUI

let lines = Line.parse(
  """
  [offset:200]
  [ar:Example]
  [00:04.50][00:07.50]<00:04.50>one <00:05.10>two
  [00:04.50]translation
  [00:00.20]first
  [01:64]bad
  """)
precondition(lines.count == 3 && lines[0].time == 0)
precondition(lines[1].words == "one two" && lines[1].translation == "translation")
precondition(abs(lines[2].syllables[1].time - 7.9) < 0.0001)
precondition(Line.parse("[00:01.23]雨").first?.romanized.isEmpty == false)
let sample = SongInfo(
  title: "After Rain (feat. Someone)", artist: "Scarrlett, Someone", album: "Extras", duration: 40)
let recording = Recording(
  id: 1, trackName: "After Rain - 2024 Remaster", artistName: "Scarrlett", duration: 42,
  syncedLyrics: "[00:02.5]After rain")
precondition(recording.score(for: sample) != nil)
var other = recording
other.duration = 60
precondition(other.score(for: sample) == nil)
other = recording
other.artistName = "Different artist"
precondition(other.score(for: sample) == nil)
other = recording
other.trackName = "After Rain (Live)"
precondition(other.score(for: sample) == nil)
var duet = Recording(
  id: 2, trackName: "After Rain", artistName: "Scarrlett & Guest", albumName: "Extras",
  duration: 197, syncedLyrics: "[00:01]After rain")
let extended = SongInfo(title: "After Rain", artist: "Scarrlett", album: "Extras", duration: 193)
precondition(duet.score(for: extended) != nil)
duet.albumName = "Wrong album"
precondition(duet.score(for: extended) == nil)
let ttml = """
  <tt><head><metadata/></head><body><div>
  <p begin="01:02.00" end="00:01:06.00"><span begin="62s">After</span> <span begin="64000ms">rain</span></p>
  <p begin="67.5s" end="70s">Home</p>
  </div></body></tt>
  """
let xml = Line.read(ttml)
precondition(
  xml.count == 2 && xml[0].words == "After rain" && xml[0].time == 62 && xml[1].time == 67.5)
precondition(xml[0].syllables.map(\.time) == [62, 64, 66])
precondition(xml[0].cues[0].fraction(64) == 1 && xml[0].cues[1].fraction(64) == 0)
precondition(xml[0].cues[0].fraction(60) == 0 && xml[0].cues[1].fraction(67) == 1)
precondition(TimedXML.parse("<!DOCTYPE tt><tt/>").isEmpty)
precondition(Line(time:0,words:"a b").cues.isEmpty)
print("Passed alternate release matching, timing, TTML and karaoke tests.")

let app = NSApplication.shared
UserDefaults.standard.set(false,forKey:"motion")
let p = Player()
p.select("Preview")
p.browser.loading=true
p.browser.select(.player)
let host = NSHostingView(rootView: Deck(p: p))
host.frame = NSRect(x: 0, y: 0, width: 1060, height: 686)
let window = NSWindow(
  contentRect: host.bounds, styleMask: [.borderless], backing: .buffered, defer: false)
window.appearance = NSAppearance(named: .darkAqua)
window.contentView = host
@MainActor func render(_ seconds: Double = 0.1) {
  host.layoutSubtreeIfNeeded()
  RunLoop.main.run(until: Date().addingTimeInterval(seconds))
  host.layoutSubtreeIfNeeded()
}
let deadline = Date().addingTimeInterval(15)
while p.audio == nil && p.error.isEmpty && Date() < deadline { render(0.1) }
render(0.2)
precondition(p.audio != nil && abs((p.audio?.duration ?? 0) - 40) < 0.1)
precondition(p.active == 2)
if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
  host.cacheDisplay(in: host.bounds, to: bitmap)
  try bitmap.representation(using: .png, properties: [:])?.write(
    to: URL(fileURLWithPath: ".build/glass-test/render.png"))
}
p.info = SongInfo(
  title: "Someone That I Never Knew · Extended recording with a very long title",
  artist: "Kerr Mercer", album: "Someone That I Never Knew", duration: 40)
p.source = "Local"
for width: CGFloat in [750, 820, 930, 1096, 1300] {
  host.frame = NSRect(x: 0, y: 0, width: width, height: 520)
  render(0.25)
  if let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
    host.cacheDisplay(in: host.bounds, to: bitmap)
    try bitmap.representation(using: .png, properties: [:])?.write(
      to: URL(fileURLWithPath: ".build/glass-test/bar-\(Int(width)).png"))
  }
}
p.control(.shuffle(true))
p.control(.loop(true))
precondition(p.shuffle && p.loop)
p.control(.volume(0))
precondition(p.volume == 0 && p.audio?.volume == 0)
p.control(.volume(70))
precondition(p.volume == 70)
p.select("Preview")
render()
let outputHost = NSHostingView(rootView: OutputList(p: p))
let outputWindow = NSWindow(
  contentRect: NSRect(x: 0, y: 0, width: 300, height: 260), styleMask: [.borderless],
  backing: .buffered, defer: false)
outputWindow.contentView = outputHost
render()
print("Rendered output menu and compact bar. Passed volume, shuffle and repeat checks.")
p.seek(20.2)
precondition(p.active == 5)
p.seek(-1)
precondition(p.time == 0)
p.seek(100)
precondition(p.time == 40)
let dir = URL.temporaryDirectory.appending(path: UUID().uuidString)
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: dir) }
let song = dir.appending(path: "Song.wav")
try PreviewSong.audio().write(to: song)
try "[00:00.00]Hello\n[00:02.00]World".write(
  to: dir.appending(path: "Song.lrc"), atomically: true, encoding: .utf8)
p.tracks = [song, URL(fileURLWithPath: "/System/Library/Sounds/Glass.aiff")]
p.select("Local")
for _ in 0..<5 {
  p.load(0, start: false)
  p.seek(2.5)
  render()
  precondition(p.active == 1 && p.sheet.lines.count == 2)
  p.load(1, start: false)
  render()
  precondition(p.sheet.empty && p.audio != nil)
}
p.select("Preview")
render()
precondition(p.active == 2)
print(
  "Passed LRC, romanisation, video links, preview generation, seeking and repeated local switches.")

let domain = "test.likes." + UUID().uuidString
let storage = UserDefaults(suiteName: domain)!
defer { storage.removePersistentDomain(forName: domain) }
let favorites = Likes(storage)
for track in [sample, sample, extended] {
  favorites.set(track, source: "Spotify", uri: "spotify:track:example", file: nil, value: 1)
}
let restored = Likes(storage)
precondition(restored.items.map(\.song) == [extended, sample])
precondition(restored.rating(sample) == 1)
restored.remove(restored.items[0])
precondition(restored.rating(extended) == 0 && restored.items.count == 1)
restored.set(sample, source: "Spotify", uri: nil, file: nil, value: -1)
precondition(Likes(storage).items.isEmpty && restored.rating(sample) == -1)
print("Liked Songs passed persistence, duplicate, order, unlike and dislike checks.")
let artFolder=URL.temporaryDirectory.appending(path:UUID().uuidString)
defer {try? FileManager.default.removeItem(at:artFolder)}
let savedArt=Likes(storage,directory:artFolder)
savedArt.set(sample,source:"Spotify",uri:"spotify:track:sample",file:nil,value:1)
let coverTest=NSImage(size:NSSize(width:40,height:40))
coverTest.lockFocus()
NSColor.blue.setFill()
NSRect(x:0,y:0,width:40,height:40).fill()
coverTest.unlockFocus()
savedArt.cache(coverTest,for:sample)
let loadedArt=Likes(storage,directory:artFolder)
precondition(loadedArt.thumbnail(sample) != nil)
let first=loadedArt.items[0]
p.enqueue(first)
p.enqueue(first)
precondition(p.upcoming.count==1)
loadedArt.remove(first)
precondition(loadedArt.thumbnail(sample)==nil)
p.index=0
p.tracks=[song,dir.appending(path:"two"),dir.appending(path:"three")]
p.moveLocal(1,-1)
precondition(p.tracks[0]==song)
p.moveLocal(2,-1)
precondition(p.tracks[1].lastPathComponent=="three")
print("Passed cover persistence and deletion, queue duplicate and reorder checks.")

// Exercise queue edits and repeat boundaries synchronously. No recording has
// to be fetched for these transition checks.
let testTracks = (0..<5).map { n in
  LikedTrack(song: SongInfo(title:"Track \(n)", artist:"Artist", album:"Album", duration:100),
             source:"YouTube Music",uri:"TestTrack0\(n)",file:nil)
}
var priority = TrackQueue()
priority.replace(Array(testTracks.prefix(2)))
priority.request(testTracks[2],first:false)
priority.request(testTracks[3],first:false)
priority.request(testTracks[4],first:true)
priority.request(testTracks[2],first:false)
let ordered = [4,2,3,0,1].map { testTracks[$0].queueID }
precondition(priority.items.map(\.queueID) == ordered)
priority.shuffled = true
precondition(priority.items.prefix(3).map(\.queueID) == Array(ordered.prefix(3)))
priority.shuffled = false
precondition(priority.items.map(\.queueID) == ordered)
priority.remove(testTracks[4])
priority.request(testTracks[1],first:false)
precondition(priority.items.map(\.queueID) == [2,3,1,0].map { testTracks[$0].queueID })
func solidCover(_ color:NSColor) -> NSImage {
  NSImage(size:NSSize(width:32,height:32),flipped:false) { rect in
    color.setFill();rect.fill();return true
  }
}
precondition(CoverContrast.dim(solidCover(.white)) > 0.6)
precondition(CoverContrast.dim(solidCover(.black)) == 0 && CoverContrast.dim(nil) == 0)
print("PASS manual FIFO, Play Next, shuffled requests, cover luminance")
let q = Player(likes: savedArt)
q.select("YouTube Music")
q.autoplay = true
q.startCollection(testTracks, at:testTracks[0])
q.radio.replace([testTracks[4]])
q.enqueue(testTracks[4],first:true)
precondition(q.suggested.isEmpty && q.upcoming.first?.uri == testTracks[4].uri)
q.enqueue(testTracks[4])
precondition(q.upcoming.count == 4)
q.moveQueued(testTracks[4].queueID,to:testTracks[3])
precondition(q.upcoming.map(\.queueID) == testTracks.dropFirst().map(\.queueID))
q.control(.shuffle(true))
let playedID = q.upcoming[0].queueID
precondition(q.uri == testTracks[0].uri && q.upcoming.map(\.queueID) != testTracks.dropFirst().map(\.queueID))
q.nextStream(ended:true)
q.control(.shuffle(false))
precondition(q.uri == playedID && q.upcoming.map(\.queueID) == testTracks.dropFirst().filter { $0.queueID != playedID }.map(\.queueID))
q.clearQueue()
q.startCollection(testTracks,at:testTracks[0])
q.control(.loop(true))
q.control(.shuffle(true))
var firstCycle = Set<String>()
for _ in testTracks {
  precondition(firstCycle.insert(q.uri!).inserted)
  q.nextStream(ended:true)
}
precondition(firstCycle == Set(testTracks.map(\.queueID)) && q.upcoming.count == 4)
precondition(q.radioTask == nil && q.suggested.isEmpty && q.autoplay)
q.control(.shuffle(false))
q.cycleRepeat()
let beforeRepeat = q.uri
q.nextStream(ended:true)
precondition(q.repeatOne && beforeRepeat == q.uri && q.upcoming.count == 4)
q.cycleRepeat()
q.autoplay = false
q.clearQueue()
q.nextStream(ended:true)
precondition(!q.loop && !q.repeatOne && q.uri == beforeRepeat && q.nextTrack == nil)
q.select("Local")
let nav = q.browser
for tab in [Destination.home,.explore,.library] {
  nav.select(tab)
  nav.query = "retained query"
  nav.push(.category("Focus"))
  let retained = nav.path.last?.id
  nav.select(.player)
  nav.select(.player)
  nav.back()
  precondition(nav.active == tab && nav.path.count == 1 && nav.path.last?.id == retained && nav.term == "retained query")
}
print("Passed manual priority, queue edits, shuffle restoration, repeat modes and navigation checks.")

let returned=nav.path.last?.id
nav.select(.home)
nav.select(.library)
precondition(nav.path.last?.id==returned)
p.select("Preview")
p.browser.select(.player)
p.seek(10.2)
let verseID=p.sheetID
let position=p.time
let beforeStyles=p.styles.value
for preset in LyricStyle.Preset.allCases {
  p.styles.apply(preset)
  host.frame.size=NSSize(width:preset == .parallel ? 750:1060,height:686)
  render(0.16)
  precondition(p.sheetID==verseID && p.time==position && p.active==2)
}
p.styles.value=beforeStyles
p.styles.style.instant=true
p.styles.style.size=1.65
p.sheet=LyricSheet(lines:[
  Line(time:0,words:"Selamat pagi"),
  Line(time:5,words:"明日の空に広がる雲を見上げています",translation:"Look up at the clouds"),
  Line(time:9,words:"مرحبا Hello 123 بالعالم"),
  Line(time:16,words:"สวัสดีตอนเช้า"),
  Line(time:20,words:"사랑하는 사람"),
  Line(time:26,words:"清晨的太阳")],credit:"Test")
p.seek(10)
for w in [750,1300] {
  host.frame.size=NSSize(width:w,height:620)
  render(0.35)
  precondition(p.active==2)
  if let bitmap=host.bitmapImageRepForCachingDisplay(in:host.bounds) {
    host.cacheDisplay(in:host.bounds,to:bitmap)
    try bitmap.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:".build/glass-test/language-\(w).png"))
  }
}
p.styles.value=beforeStyles
print("Rendered all presets, retained detail across tabs and verified large-type multilingual layouts.")

