import SwiftUI

// A local-only window for exercising the shipping controls. Run with
// bash Tests/profile.sh Sources LyricsUI window LyricsWindow
// Its bundle ID and UserDefaults domain are independent of Scarrlett.
@main struct LyricsWindow:App {
  @State private var p=Player()
  var body:some Scene {
    Window("Lyric controls",id:"test") {
      VStack(spacing:0) {
        Deck(p:p)
        HStack {
          Button("Words") { fixture(0) }
          Button("Lines") { fixture(1) }
          Button("Plain") { fixture(2) }
          Button("Languages") { fixture(3) }
          Button("Seek") { p.seek(9.25) }
          Button("No song") { p.select("Local") }
          Button("Small") { NSApp.keyWindow?.setContentSize(.init(width:750,height:552)) }
          Button("Default") { NSApp.keyWindow?.setContentSize(.init(width:1060,height:718)) }
          Divider()
          let s=p.styles.style
          Text("\(p.styles.value.selected.isEmpty ? s.preset.rawValue:p.styles.value.selected) · \(s.source) · \(s.highlight) · \(s.follow) · \(s.reading) · \(String(format:"%.2f",s.size)) · \(String(format:"%06X",s.tones[0].rgb))")
            .lineLimit(1).truncationMode(.middle).frame(minWidth:30,maxWidth:.infinity,alignment:.leading)
          Button("Quit test") { NSApp.terminate(nil) }
        }.frame(height:32).padding(.horizontal).controlSize(.small)
      }.preferredColorScheme(.dark)
        .onAppear {
          NSApp.setActivationPolicy(.regular)
          p.browser.loading=true
          p.select("Preview");p.volume=0
          p.browser.select(.player)
          p.cover=NSImage(size:NSSize(width:600,height:600),flipped:false) { rect in
            NSGradient(colors:[.systemPink,.black,.systemIndigo])?.draw(in:rect,angle:42)
            return true
          }
          p.startClock()
          NSApp.activate(ignoringOtherApps:true)
        }
    }.windowStyle(.hiddenTitleBar).defaultSize(width:1060,height:718)
  }
  func fixture(_ i:Int) {
    if p.info == nil { p.select("Preview");p.volume=0;p.browser.select(.player) }
    var lines=PreviewSong.lines
    if i==1 { for j in lines.indices { lines[j].syllables=[] } }
    if i==3 {
      lines[2]=Line(time:8,words:"星がほどける",translation:"Stars come undone",
        syllables:[.init(time:8,text:"星",end:9),.init(time:9,text:"が",end:10),.init(time:10,text:"ほどける",end:12)],
        pronunciation:"Hoshi ga hodokeru",language:"JA_jp")
      lines[3]=Line(time:12,words:"مساء النور 🌙",translation:"Evening light",language:"ar-EG")
    }
    p.choose(i==2 ? .init(plain:lines.map(\.words).joined(separator:"\n"),credit:"Plain fixture"):.init(lines:lines,credit:"Timed fixture"))
    p.seek(10.1)
  }
}
