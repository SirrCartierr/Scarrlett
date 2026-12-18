import SwiftUI
import AVFoundation

// Independent viewport measurement on the rendered button, downstream of
// layout, ScrollPosition and the native scroll view. Never read the target.
struct FollowMarker: View {
  let index: Int
  let active: Bool
  var body: some View {
    if active {
      Color.clear.allowsHitTesting(false)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .scrollView) } action: { rect in
          FollowProbe.rect = rect
          FollowProbe.line = index
        }
    }
  }
}

@Observable @MainActor final class FollowProbe {
  static var rect = CGRect.zero
  static var line = -1
  let p = Player()
  var size = CGSize(width:473, height:424)
  var status = "Ready"
  var busy = false
  var failures = 0
  let dir = Bundle.main.bundleURL.deletingLastPathComponent()
  let log: FileHandle
  init() {
    let file=dir.appending(path:"positions.tsv")
    FileManager.default.createFile(atPath:file.path,contents:nil)
    log=try! FileHandle(forWritingTo:file)
    write("case\tmode\twidth\theight\tclock\texpected\tactive\tmeasured\tfocusY\terrorPt\tpassed")
    p.styles.style = .make(.velvet)
    p.styles.style.follow="Manual"
    p.select("Preview")
    p.volume=0
    p.choose(.init(lines:Self.lines))
    p.startClock()
  }
  static let interval=1.12
  static let lines:[Line]=(0..<34).map { i in
    let t = Double(i)*interval
    if i%6==2 { return Line(time:t,words:"Across the water we keep walking in the morning light",translation:"Au bord de l’eau",language:"en") }
    if i%6==4 { return Line(time:t,words:"星がほどける",translation:"Stars come undone",pronunciation:"Hoshi ga hodokeru",language:"ja") }
    return Line(time:t,words:"After rain \(i)",syllables:[.init(time:t,text:"After ",end:t+0.48),.init(time:t+0.48,text:"rain \(i)",end:t+1)],language:"en")
  }
  func write(_ s:String) { log.write(Data((s+"\n").utf8)) }
  func measure(_ name:String,_ expected:Int,focus:CGFloat?=nil,manual:Bool=false) {
    let e = (focus ?? Self.rect.midY)-size.height/2
    let valid = p.active==expected && Self.line==expected && (manual ? abs(e)>size.height/2 : abs(e)<2)
    if !valid { failures+=1 }
    write([name,p.styles.style.follow,String(Int(size.width)),String(Int(size.height)),
           String(format:"%.3f",p.displayTime),String(expected),String(p.active ?? -1),String(Self.line),
           String(format:"%.2f",focus ?? Self.rect.midY),String(format:"%.2f",e),String(valid)].joined(separator:"\t"))
    status="\(name)  ·  \(p.active ?? -1)  ·  \(String(format:"%.1f",e)) pt"
  }
  func wait(_ seconds:Double) async { try? await Task.sleep(for:.seconds(seconds)) }
  func sample() { measure("pointer",p.active ?? -1) }
  func run() async {
    guard !busy else { return }
    busy=true
    defer { busy=false }
    failures=0
    if p.playing { p.control(.toggle) }
    p.styles.style = .make(.velvet)
    p.styles.style.follow="Manual"
    p.choose(.init(lines:Self.lines))
    p.seek(0)
    await wait(0.4)
    p.control(.toggle)
    await wait(4.85)
    measure("manual",4,manual:true)
    p.styles.style.follow="Glide"
    await wait(0.18)
    measure("resume",4)
    for mode in ["Glide","Line"] {
      size = mode=="Glide" ? CGSize(width:473,height:424) : CGSize(width:326,height:254)
      p.styles.style.follow=mode
      p.seek(0)
      let started=ProcessInfo.processInfo.systemUptime
      for i in 0..<32 {
        while p.displayTime < Double(i)*Self.interval+1.02 {
          if ProcessInfo.processInfo.systemUptime-started > 41 || !p.playing {
            write("ERROR: audio did not advance");status="Clock failed";return
          }
          await wait(0.012)
        }
        measure("audio",i)
      }
    }
    if p.playing { p.control(.toggle) }
    p.styles.style.follow="Glide"
    for i in [26,5,6,18,1,33,0] {
      p.seek(Double(i)*Self.interval+0.08)
      await wait(0.19)
      measure("seek",i)
    }
    p.seek(11.35)
    await wait(0.3)
    for dim in [CGSize(width:470,height:397),CGSize(width:310,height:223),CGSize(width:310,height:363)] {
      size=dim
      await wait(0.42)
      measure("resize",10)
    }
    // Repeat at the opposite panel sizes with a controlled, faster clock.
    p.styles.style.travel=0.10
    for mode in ["Glide","Line"] {
      size = mode=="Line" ? CGSize(width:473,height:424) : CGSize(width:326,height:254)
      p.styles.style.follow=mode
      p.seek(0)
      await wait(0.35)
      for i in 0..<32 {
        p.time=Double(i)*Self.interval+0.05
        await wait(0.22)
        measure("controlled",i)
      }
    }
    p.styles.style = .make(.velvet)
    size=CGSize(width:310,height:205)
    await checkOverflow()
    size=CGSize(width:473,height:424)
    do { try await checkTracks() }
    catch { failures+=1; write("Track check failed: \(error)") }
    p.select("Preview")
    p.volume=0
    p.choose(.init(lines:Self.lines))
    p.seek(11.35)
    await wait(0.4)
    measure("return",10)
    status="Finished · \(failures) failures"
    write(status)
  }
  func checkOverflow() async {
    let words:[Line.Word]=(0..<38).map { i in
      Line.Word(time:Double(i)*0.45,text:"river\(i) ",end:Double(i+1)*0.45)
    }
    let verse=Line(time:0,words:words.map(\.text).joined(),syllables:words)
    p.choose(.init(lines:[verse]))
    let style=p.styles.style
    let key=LyricTypes(p.sheetID,width:size.width,style:style)
    let shape=TypesetVerse(verse,key,style).original
    precondition(shape.height>size.height)
    for i in [0,17,37,5,0] {
      p.seek(words[i].time+0.1)
      await wait(0.38)
      let box=shape.fragments.first { $0.cue==i }!.rect
      measure("wrapped-seek",0,focus:Self.rect.minY+box.midY)
    }
    p.control(.toggle)
    for i in [3,6,9] {
      await wait(max(0,words[i].time+0.35-p.displayTime))
      let box=shape.fragments.first { $0.cue==i }!.rect
      measure("wrapped-audio",0,focus:Self.rect.minY+box.midY)
    }
    if p.playing { p.control(.toggle) }
    let translated=Line(time:0,words:"Rain",translation:String(repeating:"Au bord de l’eau ", count:22))
    p.choose(.init(lines:[translated]))
    await wait(0.44)
    let primary=TypesetVerse(translated,key,style).original
    precondition(Self.rect.height>size.height)
    measure("translation",0,focus:Self.rect.minY+primary.height/2)
  }

  func checkTracks() async throws {
    let folder=FileManager.default.temporaryDirectory.appending(path:UUID().uuidString)
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
    defer { try? FileManager.default.removeItem(at:folder) }
    let wav=try PreviewSong.audio()
    let files=["First.wav","Second.wav"].map { folder.appending(path:$0) }
    for url in files { try wav.write(to:url) }
    p.select("Local")
    p.volume=0
    p.tracks=files
    p.load(0)
    p.choose(.init(lines:Self.lines))
    p.seek(20*Self.interval+0.10)
    await wait(0.5)
    measure("track-a",20)
    let old=p.selectionID
    precondition(p.playing && p.audio?.isPlaying==true)
    p.control(.next)
    p.choose(.init(lines:PreviewSong.lines))
    await wait(0.54)
    precondition(p.selectionID != old && p.playing && p.displayTime>0 && p.index==1)
    measure("track-b",0)
    p.seek(16.10)
    await wait(0.38)
    measure("track-b",4)
    p.control(.toggle)
  }
}

@main struct FollowProof:App {
  @State private var model=FollowProbe()
  var body: some Scene {
    Window("Scarrlett · Muted lyric check",id:"follow") {
      let p=model.p
      VStack {
        Text(model.status)
        Karaoke(p:p,look:.original).frame(width:model.size.width,height:model.size.height)
          .background(Color.black).overlay(Rectangle().frame(height:1).opacity(0.25).allowsHitTesting(false))
        Text("\(p.styles.style.follow) · \(p.active ?? -1) · \(p.displayTime,specifier:"%.1f")")
        HStack {
          Button("Run") { Task { await model.run() } }.disabled(model.busy)
          Button("Play") { p.control(.toggle) }
          Button("Glide") { p.styles.style.follow="Glide" }
          Button("Manual") { p.styles.style.follow="Manual" }
          Button("Seek") { p.seek(23.7) }
          Button(p.styles.style.idle==0 ? "Click":"Delay") { p.styles.style.idle=p.styles.style.idle==0 ? 4:0 }
          Button("Sample") { model.sample() }
          Button("Quit") { NSApp.terminate(nil) }
        }.controlSize(.small)
      }.frame(width:550,height:546).preferredColorScheme(.dark)
        .onAppear { NSApp.setActivationPolicy(.regular);NSApp.activate(ignoringOtherApps:true) }
    }.windowResizability(.contentSize)
  }
}
