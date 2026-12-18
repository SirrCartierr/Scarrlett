import SwiftUI

// Manual, muted integration test with real catalogue data. Keep choices in
// the temporary test folder so the shipping app's saved matches are untouched.
@main struct PlayerWindow:App {
  @State private var p=Player(lyrics:LyricDepot(directory:URL.temporaryDirectory.appending(path:"Scarrlett118-QA/cache")),
    choices:LyricChoices(directory:URL.temporaryDirectory.appending(path:"Scarrlett118-QA/choices")))
  func play(_ id:String) {
    let original=id=="F7JB71hwjeU"
    let song=SongInfo(title:original ? "Fly Away":"Fly Away Pt. 2",artist:original ? "Wale":"Wale & Summer Walker",album:original ? "everything is a lot.":"Fly Away Pt. 2",duration:original ? 176:224)
    p.playStream(.init(song:song,source:"YouTube Music",uri:id,file:nil))
    p.browser.select(.player)
  }
  var body:some Scene {
    Window("Scarrlett · live lyric check",id:"test") {
      VStack(spacing:0) {
        Deck(p:p)
        HStack {
          Button("Part two") {play("7YkO0tNnvZM")}
          Button("Other edit") {play("kSWGPxFDCuk")}
          Button("Original") {play("F7JB71hwjeU")}
          Button("Seek") {p.seek(100)}
          Button("Small") {NSApp.keyWindow?.setContentSize(.init(width:750,height:580))}
          Button("Default") {NSApp.keyWindow?.setContentSize(.init(width:1060,height:718))}
          Text("Rows \(p.sheet.lines.count) · cues \(p.sheet.lines.filter{!$0.cues.isEmpty}.count) · \(p.sheet.timingLabel) · \(p.pinnedLyrics ? "Saved":"Auto")").lineLimit(1)
          Button("Quit test") {p.stop();NSApp.terminate(nil)}
        }.frame(height:32).controlSize(.small)
      }.preferredColorScheme(.dark)
        .onAppear {
          NSApp.setActivationPolicy(.regular)
          let clock=ProcessInfo.processInfo.systemUptime
          let path=Bundle.main.bundleURL.deletingLastPathComponent().appending(path:Bundle.main.bundleURL.lastPathComponent+".log")
          FileManager.default.createFile(atPath:path.path,contents:nil)
          let log=try? FileHandle(forWritingTo:path)
          p.trace={t,event in
            if !event.hasPrefix("waiting") {
              try? log?.write(contentsOf:Data((String(format:"%.3f ",t-clock)+event+"\n").utf8))
            }
          }
          p.browser.loading=true
          p.select("YouTube Music");p.control(.volume(0));p.online=true;p.unison=true;p.betterLyrics=true
          p.autoplay=false;p.startClock()
          play("7YkO0tNnvZM")
          NSApp.activate(ignoringOtherApps:true)
        }
    }.windowStyle(.hiddenTitleBar).defaultSize(width:1060,height:718)
  }
}
