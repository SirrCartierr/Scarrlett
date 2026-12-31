import SwiftUI

struct LyricsStyleButton:View {
  let open:()->Void
  var body:some View {
    Button("Lyrics Style",systemImage:"textformat",action:open)
      .buttonStyle(.glass).help("Personalise lyrics")
  }
}

// This clock has no audio, browser session, or queue. The same renderer
// receives a different sheet, but the palette and style still belong to p.
struct VersePreview:View {
  let p:Player
  @AppStorage("cinematicLyrics") private var cinematic=false
  let demo:Bool
  var height:CGFloat=156
  @AppStorage("look") private var look=Look.original
  @State private var clock:Player?
  static let example:[Line] = [
    .init(time:0,words:"The city turns to gold",language:"en"),
    .init(time:2,words:"Red threads of light",syllables:[
      .init(time:2,text:"Red",end:2.45),.init(time:2.55,text:"threads",end:3.25),
      .init(time:3.25,text:"of",end:3.55),.init(time:3.6,text:"light",end:5.6)],language:"en",finish:5.9),
    .init(time:6,words:"星がほどける",translation:"Stars come undone",syllables:[
      .init(time:6,text:"星",end:6.85),.init(time:6.9,text:"が",end:7.2),
      .init(time:7.5,text:"ほどける",end:9.6)],pronunciation:"Hoshi ga hodokeru",language:"ja",finish:9.85),
    .init(time:10,words:"Kita pulang perlahan",translation:"We take our time going home",language:"ms"),
    .init(time:13,words:"A little closer now",syllables:[
      .init(time:13,text:"A",end:13.12),.init(time:13.14,text:"little",end:13.39),
      .init(time:13.4,text:"closer",end:13.78),.init(time:13.8,text:"now",end:15.7)],language:"en"),
    .init(time:16,words:"Before the sun comes up we watch the last of the city lights fade into morning",language:"en")
  ]
  var body:some View {
    ZStack {
      // scaledToFill artwork is much taller than this short strip. Clipping
      // only changes drawing. Never let that image intercept neighbouring rows.
      if cinematic {
        CinematicBackdrop(p:p,look:look)
      } else {
        Aura(p:p,look:look,nowPlaying:true,miniature:true)
          .allowsHitTesting(false).accessibilityHidden(true)
      }
      if demo {
        if let clock { Karaoke(p:clock,look:look,preview:true,owner:p) }
      } else { Karaoke(p:p,look:look,preview:true,owner:p) }
    }.frame(height:height)
      .clipShape(.rect(cornerRadius:14))
      .contentShape(.rect(cornerRadius:14))
      .overlay {
        RoundedRectangle(cornerRadius:14).strokeBorder(.white.opacity(0.16))
          .allowsHitTesting(false)
      }
      .task(id:demo) {
        guard demo else { clock=nil; return }
        let clock=Player()
        self.clock=clock
        clock.sheet = .init(lines:Self.example,credit:"Timed example")
        clock.time=2.15
        var last=ProcessInfo.processInfo.systemUptime
        while !Task.isCancelled {
          try? await Task.sleep(for:.milliseconds(20))
          if Task.isCancelled { return }
          let now=ProcessInfo.processInfo.systemUptime
          clock.time=(clock.time+now-last).truncatingRemainder(dividingBy:20)
          last=now
        }
      }
  }
}

@Observable @MainActor final class StyleEdit {
  var naming=""
  private let book:StyleBook
  private let opening:StyleBook.Collection
  private(set) var finished=false
  var expanded=false
  @discardableResult func cancelNaming()->Bool {
    guard !naming.isEmpty else { return false }
    naming=""
    return true
  }
  init(_ book:StyleBook) { self.book=book;opening=book.value }
  func finish(save:Bool) {
    guard !finished else { return }
    finished=true
    naming=""
    if save { book.commit() } else { book.value=opening }
  }
}


// The panel and the four click-away regions share exactly the same edges.
// Measure the real bar (including its padding) rather than guessing its height.
struct StylePanelLayout {
  let size: CGSize
  let panel: CGRect

  init(size: CGSize, barTop: CGFloat?, expanded: Bool) {
    self.size = size
    let available = min(size.height, barTop ?? size.height)
    let width = min(480, max(0, size.width - 32))
    let height = min(expanded ? 624 : 374, max(0, available - 28))
    panel = CGRect(x: floor((size.width - width) / 2), y: floor((available - height) / 2),
                   width: width, height: height)
  }

  var outside: [CGRect] {
    [CGRect(x: 0, y: 0, width: size.width, height: panel.minY),
     CGRect(x: 0, y: panel.maxY, width: size.width, height: size.height - panel.maxY),
     CGRect(x: 0, y: panel.minY, width: panel.minX, height: panel.height),
     CGRect(x: panel.maxX, y: panel.minY, width: size.width - panel.maxX, height: panel.height)]
  }
}

struct StylePanel: View {
  let p: Player
  let session: StyleEdit
  let layout: StylePanelLayout
  let close: (Bool) -> Void

  var body: some View {
    let frame = layout.panel
    let shape = RoundedRectangle(cornerRadius: 23, style: .continuous)
    ZStack(alignment: .topLeading) {
      Color.black.opacity(0.24).allowsHitTesting(false)
      ForEach(Array(layout.outside.enumerated()), id: \.offset) { _, rect in
        Color.clear.frame(width: rect.width, height: rect.height)
          .contentShape(Rectangle())
          .onTapGesture { close(false) }
          .accessibilityHidden(true)
          .position(x: rect.midX, y: rect.midY)
      }
      StyleEditor(p:p, book:p.styles, session:session, height:frame.height, close:close)
        .frame(width:frame.width, height:frame.height)
        .contentShape(Rectangle())
        .foregroundStyle(.white)
        .background(.black.opacity(0.52), in:shape)
        .scarrlettGlass(23)
        .shadow(color:.black.opacity(0.24), radius:20, y:8)
        .position(x:frame.midX, y:frame.midY)
        .zIndex(1)
    }
    .frame(width:layout.size.width, height:layout.size.height)
    .environment(\.colorScheme,.dark)
  }
}

private struct LyricContent {
  var words=false
  var codes=Set<String>()
  var pronunciation=Set<String>()
  var translation=Set<String>()
  init(_ lines:[Line]=[]) {
    for line in lines {
      words = words || !line.cues.isEmpty
      codes.insert(line.language)
      if !line.pronunciation.isEmpty { pronunciation.insert(line.language) }
      if !line.translation.isEmpty { translation.insert(line.language) }
    }
  }
  func availability(_ language:String)->String {
    if codes.isEmpty { return "No lyrics yet. Try the timed example." }
    let all=language=="All"
    if !all && !codes.contains(language) { return "This language isn’t in the current song. Your choice applies when it appears." }
    let roman=all ? !pronunciation.isEmpty:pronunciation.contains(language)
    let translated=all ? !translation.isEmpty:translation.contains(language)
    if !roman && !translated { return "No pronunciation or translation available. Try the timed example." }
    if !roman { return "Translation available. No pronunciation for these lyrics." }
    if !translated { return "Pronunciation available. No translation for these lyrics." }
    return "Pronunciation and translation available on matching lines."
  }
}

struct StyleEditor:View {
  let p:Player
  @Bindable var book:StyleBook
  @Bindable private var session:StyleEdit
  private let close:(Bool)->Void
  private let height:CGFloat
  @State private var sample=false
  @State private var content=LyricContent()
  @State private var previousIdle=4.0
  private static let faces=["System","Rounded","Serif","Mono"] + NSFontManager.shared.availableFontFamilies.sorted().filter { !["System","Rounded","Serif","Mono"].contains($0) }
  @AppStorage("look") private var look=Look.original
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var low=ProcessInfo.processInfo.economise
  private var effects:Bool { s.effectsAllowed(reduce:reduced,economical:low) }
  private var hasWords:Bool { content.words }
  private var demo:Bool { p.sheet.empty || sample }
  private var plain:Bool { !demo && p.sheet.lines.isEmpty }
  private var restriction:String? {
    if s.instant { return "Instant keeps sync and pauses transitions, lift, scale, glow and blur." }
    if reduced { return "Reduce Motion pauses effects. Your settings are saved." }
    if low { return "Power or thermal limits have paused effects. Your settings are saved." }
    return nil
  }
  private var timing:String {
    if p.sheet.empty { return "No song lyrics" }
    if demo { return "Words + lines" }
    return hasWords ? "Word timing":plain ? "Plain lyrics":"Line timing"
  }
  init(p:Player,book:StyleBook,openPanel:String?=nil,session:StyleEdit?=nil,height:CGFloat=624,close:@escaping (Bool)->Void={ _ in }) {
    self.p=p; self.book=book; self.session=session ?? StyleEdit(book)
    self.height=height; self.close=close
    if session == nil { self.session.expanded = openPanel != nil }
    _panel=State(initialValue:openPanel ?? "Flow")
  }
  @State private var panel="Flow"
  private var expanded:Bool { session.expanded }
  private var compact:Bool { expanded && height < 490 }
  @FocusState private var namingFocused:Bool
  @State private var language="All"
  @State private var name=""
  @State private var slot=0
  @State private var hex=""
  @State private var badHex=false
  @Environment(\.accessibilityReduceTransparency) private var solid
  private var s:LyricStyle { book.style }
  private var tone:LyricStyle.Tone { s.colours(accent:p.accent,theme:look.lyricTint,contrast:false)[slot] }
  private var invalid:Bool { badHex }
  private var roleHelp:String {
    switch slot {
    case 0: "Active colours plain lyrics and the current line. A timed sweep starts with this ink at 66% opacity."
    case 1: "Sung fills the current line in Timed mode with real word cues. It also tints the background gradient."
    case 2: "Upcoming colours future lines in synced lyrics."
    case 3: "Past colours completed lines in synced lyrics."
    default: "Secondary colours available pronunciation and translation."
    }
  }
  private var fontNotice:String? {
    guard !["System","Rounded","Serif","Mono"].contains(s.face) else { return nil }
    let actual=LyricShape.font(s.face,22,s.weight)
    let expected=LyricShape.font("System",22,s.weight)
    func weight(_ font:NSFont)->Double {
      ((font.fontDescriptor.object(forKey:.traits) as? [NSFontDescriptor.TraitKey:Any])?[.weight] as? NSNumber)?.doubleValue ?? 0
    }
    if actual.familyName != s.face || abs(weight(actual)-weight(expected))>0.06 {
      return "Closest available match for \(s.weight) is \(actual.displayName ?? actual.fontName)."
    }
    return nil
  }
  private var selected:String { book.value.selected }
  private var title:String { selected.isEmpty ? s.preset.rawValue:selected }
  private var newName:String { name.trimmingCharacters(in:.whitespacesAndNewlines) }
  private func pick(_ label:String,_ value:Binding<String>,_ choices:[String])->some View {
    Picker(label,selection:value) { ForEach(choices,id:\.self) { Text($0).tag($0) } }
      .pickerStyle(.menu).frame(maxWidth:.infinity,alignment:.leading)
  }
  private func slider(_ label:String,_ value:Binding<Double>,_ range:ClosedRange<Double>,step:Double=0.01,suffix:String="")->some View {
    HStack {
      Text(label).frame(width:124,alignment:.leading)
      Slider(value:value,in:range,step:step).accessibilityLabel(label)
      Text(String(format:step >= 1 ? "%.0f":"%.2f",value.wrappedValue)+suffix)
        .monospacedDigit().foregroundStyle(.secondary).frame(width:58,alignment:.trailing)
    }
  }
  private var cards:some View {
    HStack(spacing:5) {
      ForEach(LyricStyle.Preset.allCases,id:\.self) { preset in
        let template=LyricStyle.make(preset)
        let chosen=selected.isEmpty && s.preset == preset
        Button {
          book.apply(preset);syncHex()
        } label:{
          VStack(spacing:5) {
            ZStack {
              RoundedRectangle(cornerRadius:10).fill(template.tones[1].color.opacity(preset == .ink ? 0.05:0.16))
              VStack(spacing:1) {
                Text("Aa").font(.system(size:19,weight:preset == .ink ? .medium:.bold,design:template.face=="Rounded" ? .rounded:.default))
                  .foregroundStyle(preset == .pulse ? template.tones[1].color:template.tones[0].color)
                  .shadow(color:Palette.champagne.opacity(template.glow),radius:4)
                if preset == .garnet {
                  Capsule().fill(LinearGradient(colors:[template.tones[1].color,template.tones[4].color],startPoint:.leading,endPoint:.trailing)).frame(width:20,height:2)
                }
                if preset == .parallel { Capsule().fill(.secondary).frame(width:21,height:2) }
              }
            }.frame(height:compact ? 31:42).overlay {
              RoundedRectangle(cornerRadius:10)
                .stroke(.white.opacity(chosen ? 0.85:0.1),lineWidth:chosen ? 1.5:0.5)
                .allowsHitTesting(false)
            }
            Text(preset.rawValue).font(.system(size:10,weight:chosen ? .bold:.medium)).lineLimit(1)
          }.frame(maxWidth:.infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(preset.rawValue).accessibilityAddTraits(chosen ? .isSelected:[])
      }
    }
  }
  private var flow:some View {
    Group {
      HStack {
        pick("Follow",$book.style.follow,[LyricStyle.defaultFollow,"Line","Manual"])
        pick("Place",$book.style.placement,["Top",LyricStyle.defaultPlacement,"Lower"])
      }
      if s.follow=="Manual" {
        HStack {
          Text("Manual pauses automatic scrolling.").font(.caption)
          Spacer()
          Button("Use Glide + Centre") {
            book.style.follow=LyricStyle.defaultFollow
            book.style.placement=LyricStyle.defaultPlacement
          }
        }
      }
      HStack {
        pick("Highlight",$book.style.highlight,["Timed","Line","Quiet"])
        Toggle("Instant",isOn:$book.style.instant).toggleStyle(.switch)
      }
      if !plain, let restriction { Text(restriction).font(.caption) }
      Text(s.highlight=="Quiet" ? "Quiet highlights whole lines with softer glow and less scaling.":s.highlight=="Line" ? "Line highlights each full line at its timestamp.":"Timed sweeps through supplied word cues and falls back to whole lines.").font(.caption).foregroundStyle(.secondary)
      if effects {
        if s.follow != "Manual" {
        slider("Travel time",$book.style.travel,0.10...1.40,suffix:" s")
        Text("Line uses 36% of Glide’s travel time. Fast passages shorten both.").font(.caption).foregroundStyle(.secondary)
        pick("Easing",$book.style.easing,["Spring","Soft","Precise"])
        if s.easing == "Spring" { slider("Bounce",$book.style.bounce,0...0.4) }
        }
        slider("Neighbour fade",$book.style.fade,0...1,suffix:" s")
        slider("Word lift",$book.style.lift,0...3).disabled(s.highlight != "Timed" || (!demo && !hasWords))
        if s.highlight != "Timed" || (!demo && !hasWords) {
          Text("Word lift needs Timed and word cues. Try the timed example.").font(.caption)
        }
        slider("Scale change",$book.style.scale,0...0.12)
        slider("Glow",$book.style.glow,0...1)
      }
      if s.follow != "Manual" {
        Toggle("Resume only when I click",isOn:Binding(get:{s.idle==0},set:{ click in
          if click { previousIdle=s.idle;book.style.idle=0 } else { book.style.idle=max(1,previousIdle) }
        }))
        if s.idle>0 { slider("Resume after",$book.style.idle,1...15,step:1,suffix:" s") }
      }
      Text("Follow and fade appear as lines change. Scroll to pause following. Word lift skips connected right-to-left text.").font(.caption).foregroundStyle(.secondary)
    }
  }
  private func applyColour(_ rgb:Int) {
    guard !session.finished else { return }
    book.style.setColour(rgb,slot:slot,accent:p.accent,theme:look.lyricTint)
    badHex=false
    hex=String(format:"%06X",rgb)
  }
  private var colour:some View {
    Group {
      pick("Palette",Binding(get:{s.source},set:{ name in
        book.style.setPalette(name,accent:p.accent,theme:look.lyricTint);syncHex()
      }),["Album","Fixed","Follow app"])
      HStack(spacing:4) {
        ForEach(0..<5,id:\.self) { i in
          let ink=s.colours(accent:p.accent,theme:look.lyricTint,contrast:false)[i]
          Capsule().fill(ink.color.opacity(ink.opacity)).frame(height:5)
        }
      }.accessibilityHidden(true)
      Picker("Text",selection:$slot) {
        ForEach(Array(["Active","Sung","Upcoming","Past","Secondary"].enumerated()),id:\.offset) { i,label in Text(label).tag(i) }
      }.pickerStyle(.segmented).labelsHidden().controlSize(.small)
      HStack {
        ColorPicker("Colour",selection:Binding(get:{tone.color},set:{ c in
          if let rgb=NSColor(c).usingColorSpace(.sRGB) {
            func byte(_ value:CGFloat)->Int { Int((min(1,max(0,value))*255).rounded()) }
            applyColour(byte(rgb.redComponent)<<16 | byte(rgb.greenComponent)<<8 | byte(rgb.blueComponent))
          }
        }),supportsOpacity:false)
        Text("#")
        TextField("Hex",text:Binding(get:{hex},set:{ value in
          hex=value
          if let rgb=LyricStyle.hex(value) { applyColour(rgb) }
          else { badHex=true }
        })).frame(width:82).accessibilityLabel("Six-digit hex")
        Spacer()
        Button("Save swatch") {
          book.saveSwatch(tone.rgb)
        }.disabled(invalid)
      }
      .id("picker-\(slot)")
      if invalid {
        HStack {
          Text("Enter six hex digits, for example #FF648C.").foregroundStyle(.orange)
          Button("Revert") { syncHex() }
        }.font(.caption)
      }
      HStack {
        ForEach(book.value.swatches,id:\.self) { rgb in
          Button { applyColour(rgb) } label:{
            Circle().fill(LyricStyle.Tone(rgb).color).frame(width:21,height:21)
              .overlay { Circle().strokeBorder(.white.opacity(tone.rgb == rgb ? 1:0.25),lineWidth:tone.rgb == rgb ? 2:0.5).allowsHitTesting(false) }
          }
            .buttonStyle(.plain).accessibilityAddTraits(tone.rgb == rgb ? .isSelected:[])
            .accessibilityLabel(String(format:"Use colour #%06X",rgb))
        }
      }
      Text(roleHelp).font(.caption).foregroundStyle(.secondary)
      Text(s.source == "Fixed" ? "Fixed colours stay the same across songs.":(s.preset == .afterglow || (s.preset == .scarrlett && s.source=="Album") ? "Active and Sung follow the palette.":"Sung follows the palette.")+" Editing a colour pins all five inks.").font(.caption)
      slider("Opacity",$book.style.tones[slot].opacity,0.15...1).id(slot)
      slider("Background dim",$book.style.dim,0...1)
      slider("Glow",$book.style.glow,0...1).disabled(!effects || plain)
      Toggle("Subtle gradient",isOn:$book.style.gradient)
      Text("Dim and gradient cover Now Playing. Appearance brightness is separate.").font(.caption).foregroundStyle(.secondary)
    }
  }
  private var type:some View {
    Group {
      pick("Typeface",$book.style.face,Self.faces.contains(s.face) ? Self.faces:[s.face]+Self.faces)
      HStack {
        pick("Weight",$book.style.weight,["Regular","Medium","Semibold","Bold","Heavy"])
        pick("Align",$book.style.alignment,["Natural","Left","Centre","Right"])
      }
      if let fontNotice { Text(fontNotice).font(.caption) }
      slider("Text size",$book.style.size,0.65...1.75)
      slider("Text width",$book.style.width,0.60...1)
      slider("Line spacing",$book.style.spacing,0...18,step:1)
      slider("Verse gap",$book.style.gap,0.18...1.1)
      slider("Edge fade",$book.style.edge,0...0.32)
      slider("Inactive blur",$book.style.blur,0...2.5).disabled(!effects || plain)
      Text("Line spacing separates wrapped rows. Verse gap separates lyric groups.").font(.caption).foregroundStyle(.secondary)
    }
  }
  private var languages:some View {
    Group {
      Picker("Language",selection:$language) {
        Text("All languages").tag("All")
        ForEach(Set(LyricLanguage.codes).union(content.codes).union(s.languages.keys).sorted(),id:\.self) { code in Text(Locale.current.localizedString(forLanguageCode:code) ?? code).tag(code) }
      }
      Picker("Show",selection:Binding(get:{language=="All" ? s.reading:s.languages[language] ?? "Default"},set:{ mode in
        if language=="All" { book.style.reading=mode }
        else { book.style.languages[language]=mode=="Default" ? nil:mode }
      })) {
        if language != "All" { Text("Use default (\(s.reading))").tag("Default") }
        Text("Original only").tag("Original")
        Text("Original + pronunciation").tag("Pronunciation")
        Text("Original + translation").tag("Translation")
        Text("Original + both").tag("Both")
      }
      Text("Song · "+content.availability(language)).font(.caption).foregroundStyle(.secondary)
      if language=="All" && !s.languages.isEmpty {
        Text("Overrides · "+s.languages.keys.sorted().joined(separator:", ")).font(.caption)
      }
      slider("Pronunciation size",$book.style.romanSize,0.4...0.95)
      slider("Pronunciation ink",$book.style.romanAlpha,0.2...1)
      slider("Translation size",$book.style.translationSize,0.4...0.95)
      slider("Translation ink",$book.style.translationAlpha,0.2...1)
      Text("Translations appear when supplied. Pronunciation uses supplied text or your Mac’s transliteration.").font(.caption).foregroundStyle(.secondary)
    }
  }
  private var actions:some View {
    HStack {
      Menu(title) {
        ForEach(book.value.saved.keys.sorted(),id:\.self) { key in Button(key) { book.select(key);syncHex() } }
        Divider()
        Button("Save As…") { session.naming="Save As";name="" }
        Button("Rename…") { session.naming="Rename";name=selected }.disabled(selected.isEmpty)
        Button("Duplicate") { book.duplicate() }
        Button("Delete",role:.destructive) { book.delete();syncHex() }.disabled(selected.isEmpty)
      }.lineLimit(1).frame(maxWidth:168)
      Button("Reset") { book.style.resetVisuals(s.preset); syncHex() }
      Spacer()
      Button("Cancel") { close(false) }.keyboardShortcut(.cancelAction)
      Button("Done") { close(true) }.disabled(invalid).buttonStyle(.glassProminent)
    }
  }
  private func syncHex() {
    hex=String(format:"%06X",tone.rgb);badHex=false
  }
  private var controls:some View {
    ScrollView {
      VStack(alignment:.leading,spacing:10) {
        if plain {
          Text("Plain lyrics use Active ink. Choose Timed example for sync and effects.").font(.caption)
        } else if panel != "Flow", let restriction {
          Text(restriction).font(.caption)
        }
        switch panel {
        case "Flow": flow.disabled(plain)
        case "Colour": colour
        case "Type": type
        default: languages
        }
      }.frame(minWidth:0,maxWidth:.infinity,alignment:.leading)
        .padding(.leading,4).padding(.trailing,14).padding(.vertical,5)
    }
    .id(panel)
    .frame(minWidth:0,maxWidth:.infinity,minHeight:0,maxHeight:.infinity)
    .contentShape(Rectangle())
    .scrollBounceBehavior(.basedOnSize)
  }

  private var naming:some View {
    VStack(alignment:.leading,spacing:5) {
      HStack {
        TextField("Style name",text:$name)
          .focused($namingFocused).accessibilityLabel("Style name")
          .onAppear { namingFocused=true }
          .onExitCommand { session.cancelNaming() }
        Button("Cancel") { session.cancelNaming() }.keyboardShortcut(.cancelAction)
        Button(session.naming) {
          book.save(newName,rename:session.naming=="Rename")
          session.cancelNaming()
        }.disabled(!book.available(newName) || invalid).keyboardShortcut(.defaultAction)
      }
      if !book.available(newName) {
        Text(newName.isEmpty ? "Enter a style name.":"That name is already in use.").font(.caption).foregroundStyle(.orange)
      } else {
        Text("Use Done to keep this style.").font(.caption).foregroundStyle(.secondary)
      }
    }
  }

  var body:some View {
    VStack(alignment:.leading,spacing:compact ? 7:10) {
      HStack {
        Text("Lyrics Style").font(.system(size:16,weight:.semibold))
        Spacer()
        Button(expanded ? "Hide controls":"Customise",systemImage:"slider.horizontal.3") {
          session.expanded.toggle()
        }.buttonStyle(.glass).controlSize(.regular)
      }
      cards
      HStack {
        Text(demo ? "Timed example · silent":"Current song").font(.caption.bold())
        Text(timing).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        Spacer()
        Button(demo ? "Use song":"Timed example") { sample = !demo }.disabled(p.sheet.empty)
      }
      GeometryReader { preview in
        VersePreview(p:p,demo:demo,height:preview.size.height)
      }
      .frame(height:expanded ? min(152,max(72,(height-250)*0.42)):nil)
      if expanded {
        Picker("Controls",selection:$panel) {
          ForEach(["Flow","Colour","Type","Languages"],id:\.self) { Text($0).tag($0) }
        }.pickerStyle(.segmented).labelsHidden().controlSize(.regular)
          .frame(maxWidth:.infinity)
        controls
      }
      Divider()
      if session.naming.isEmpty {
        VStack(alignment:.leading,spacing:5) {
          actions
          Text("Done saves. Cancel, Esc or a click outside discards edits.")
            .font(.caption).foregroundStyle(.secondary)
        }
      } else {
        naming
      }
    }.controlSize(.small)
      .padding(.horizontal,17).padding(.vertical,compact ? 12:16)
      .frame(minWidth:0,maxWidth:.infinity,maxHeight:.infinity)
      .background { if solid { Color.black.clipShape(.rect(cornerRadius:23)) } }
      .task(id:p.sheetID) {
        let id=p.sheetID
        let rows=await VerseLayout.sample.lines(for:id,sheet:p.sheet)
        guard !Task.isCancelled,id==p.sheetID else { return }
        content=LyricContent(rows)
      }
      .environment(\.colorScheme,.dark)
      .onAppear { syncHex() }
      .onChange(of:slot) { syncHex() }
      .onChange(of:tone.rgb) { syncHex() }
      .onChange(of:s.source) { syncHex() }
      .onChange(of:panel) { syncHex() }
      .onChange(of:expanded) { syncHex() }
      .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in low=ProcessInfo.processInfo.economise }
      .onReceive(NotificationCenter.default.publisher(for:ProcessInfo.thermalStateDidChangeNotification)) { _ in low=ProcessInfo.processInfo.economise }
  }
}
