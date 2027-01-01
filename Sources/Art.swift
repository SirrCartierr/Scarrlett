import SwiftUI

enum Look: String, CaseIterable {
  case original = "Scarrlett"
  case soft = "Apple Music"
  case material = "Material"
  case spicy = "Spicy"
  case record = "Vinyl"
  case poster = "Cover"
}

extension Color {
  init(rgb: Int) {
    self.init(
      red: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
      blue: Double(rgb & 255) / 255)
  }
}

// A deterministic, resolution-independent sleeve for the instrumental preview.
struct Dusk: View {
  var body: some View {
    Canvas { g, size in
      g.scaleBy(x: size.width / 600, y: size.height / 600)
      var seed: UInt64 = 771
      func rand() -> Double {
        seed = seed &* 6_364_136_223_846_793_005 &+ 1
        return Double(seed >> 32) / 4_294_967_296
      }
      let bounds = CGRect(x: 0, y: 0, width: 600, height: 600)
      let colors = [0x100307, 0x610910, 0xe14e34, 0xffb27a, 0x65121b, 0x120307].map(
        Color.init(rgb:))
      g.fill(
        Path(bounds),
        with: .linearGradient(
          .init(colors: colors), startPoint: .zero, endPoint: .init(x: 0, y: 580)))
      for _ in 0..<135 {
        let r = rand() * 1.7
        g.fill(
          Path(ellipseIn: CGRect(x: rand() * 600, y: rand() * 185, width: r, height: r)),
          with: .color(.white.opacity(rand() * 0.75)))
      }
      let sun = CGPoint(x: 345, y: 268)
      g.fill(
        Path(bounds),
        with: .radialGradient(
          .init(colors: [Color(rgb: 0xffe891), .orange.opacity(0)]), center: sun, startRadius: 16,
          endRadius: 200))
      g.fill(
        Path(ellipseIn: CGRect(x: 279, y: 202, width: 132, height: 132)),
        with: .color(Color(rgb: 0xffefc0)))
      for i in 0..<7 {
        let depth = Double(i)
        var p = Path()
        p.move(to: .init(x: 0, y: 347))
        var rough = 0.0
        for x in 0...600 {
          let a = Double(x)
          rough = rough * 0.97 + (rand() - 0.5) * 3
          let slope = pow(abs((a - 330) / 325), 1.2)
          let wave = 18 * sin(a / 60 + depth * 3) + 9 * cos(a / 23 - depth) + rough
          let y = min(347, 284 + depth * 14 - slope * (84 + depth * 5) + wave)
          p.addLine(to: .init(x: a, y: y))
        }
        p.addLine(to: .init(x: 600, y: 347))
        p.closeSubpath()
        let tint = [0xd57374, 0xb54538, 0x911931, 0x690e18, 0x4b0c13, 0x34050c, 0x170406][i]
        g.fill(p, with: .color(Color(rgb: tint)))
      }
      for _ in 0..<3700 {
        let d = rand()
        let x = rand() * 600
        let light = abs(x - 345) < (rand() * 45 + d * 80)
        let rect = CGRect(
          x: x, y: 347 + d * 253, width: rand() * (8 + 24 * d), height: 0.5 + rand() * 1.6)
        let color = light ? Color(rgb: 0xffcc92) : (rand() < 0.5 ? .black : .white)
        g.fill(Path(rect), with: .color(color.opacity(rand() * (light ? 0.70 : 0.15))))
      }
      for i in 0..<7 {
        let x = 130 + rand() * 116
        let y = 137 + rand() * 45
        let w = 4 + Double(i)
        var p = Path()
        p.move(to: .init(x: x - w, y: y - 4))
        p.addQuadCurve(to: .init(x: x, y: y), control: .init(x: x - 2, y: y - 4))
        p.addQuadCurve(to: .init(x: x + w, y: y - 6), control: .init(x: x + 2, y: y - 6))
        g.stroke(p, with: .color(.black.opacity(0.7)), lineWidth: 1.4)
      }
    }
  }
}

struct Sleeve: View {
  let p: Player
  var body: some View {
    if let image = p.cover {
      Image(nsImage: image).resizable().scaledToFill()
    } else if p.source == "Preview" {
      Dusk()
    } else {
      ZStack {
        LinearGradient(
          colors: [Color(rgb: 0x410409), Color(rgb: 0xa51420), Color(rgb: 0x190305)],
          startPoint: .topLeading, endPoint: .bottomTrailing)
        Image(systemName: "music.note").resizable().scaledToFit().padding(55).foregroundStyle(
          .white.opacity(0.65))
      }
    }
  }
}

// Two independently drifting folds. Narrow mesh rows catch the light,
// while the broad rows shade the fabric all the way to the black edges.
struct CrimsonSilk:View {
  var moving:Bool
  var interval:Double?=1.0/60
  @State private var origin=Date.now
  @State private var elapsed:TimeInterval=0
  var body:some View {
    TimelineView(.animation(minimumInterval:interval,paused:!moving)) { context in
      Self.frame(at:elapsed + (moving ? max(0,context.date.timeIntervalSince(origin)):0))
    }.accessibilityHidden(true)
      .onChange(of:moving) { _,running in
        let now=Date.now
        if running { origin=now }
        else { elapsed += max(0,now.timeIntervalSince(origin)) }
      }
  }
  // Keep the grid ordered even as a highlight rolls across a moving crest.
  // The two periods meet every 54 seconds. Dates keep tab changes phase-safe.
  static func frame(at seconds:Double)->MeshGradient {
    let red:[Float]=[0.78,0.57,0.505,0.56,0.69,0.76,0.688,0.49,0.33]
    let back:[Float]=[0.49,0.375,0.312,0.35,0.48,0.55,0.48,0.275,0.16]
    let light:[Int]=[0x510409,0x890912,0xa51420,0x720911,0x4a0409,0x51040c,0x8f0b17,0x9d111c,0x5e060d]
    var points=Array(repeating:SIMD2<Float>(0,0),count:108)
    var colors=Array(repeating:Color.black,count:108)
    let phase=seconds*2 * .pi/18, deep=seconds*2 * .pi/27
    for i in 0...8 {
      let u=Double(i)/8, x=Float(u)
      let a=back[i]+0.048*Float(sin(deep+4.8*u))
      let b=red[i]+0.062*Float(sin(phase-5.6*u+0.85))+0.012*Float(cos(deep+6*u))
      let space=max(0.055,b-a)
      let travel=Float(sin(.pi*u))
      let dx=0.062*travel*Float(sin(phase-2.4*u))
      let behind=0.043*travel*Float(cos(deep+2*u))
      let sheen=0.5+0.5*cos(phase*2-7*u)
      let y:[Float]=[0,a*0.56,a-0.045,a,a+space*0.14,a+space*0.5,b-space*0.23,b,b+0.016,b+0.074,b+(1-b)*0.69,1]
      let shade=[0x050304,0x090304,0x190305,i<4 ? 0x400409:0x300408,0x220305,0x0e0305,0x410409,light[i],0x740812,0x410409,0x180305,0x050304]
      for row in 0...11 {
        let shift=row<5 ? behind:row==5 ? (behind+dx)/2:dx
        let index=row*9+i
        points[index] = .init(x+shift,y[row])
        let color=shade[row]
        if row==7 || row==8 {
          let r=Double(color>>16)*(0.72+sheen*0.32)
          colors[index]=Color(red:r/255,green:Double((color>>8)&255)/255,blue:Double(color&255)/255)
        } else { colors[index]=Color(rgb:color) }
      }
    }
    return MeshGradient(width:9,height:12,points:points,colors:colors,background:Color(rgb:0x050304))
  }
}

// A window can be occluded even while its application is in the foreground.
private struct VisibilityProbe:NSViewRepresentable {
  @Binding var visible:Bool
  final class Probe:NSView {
    var changed:((Bool)->Void)?
    override func viewDidMoveToWindow() {
      NotificationCenter.default.removeObserver(self)
      if let window {
        NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:NSWindow.didChangeOcclusionStateNotification,object:window)
      }
      refresh()
    }
    @objc func refresh() {
      let value=window?.occlusionState.contains(.visible) == true
      DispatchQueue.main.async { [weak self] in self?.changed?(value) }
    }
  }
  func makeNSView(context:Context)->Probe {
    let v=Probe()
    v.changed={ visible=$0 }
    return v
  }
  func updateNSView(_ nsView:Probe,context:Context) {}
}
// Sample once per artwork change, never on the animation clock.
enum CoverContrast {
  static func dim(_ image: NSImage?) -> Double {
    guard let cg = image?.cgImage(forProposedRect:nil,context:nil,hints:nil),
          let ctx = CGContext(data:nil,width:12,height:12,bitsPerComponent:8,bytesPerRow:12,
            space:CGColorSpaceCreateDeviceGray(),bitmapInfo:CGImageAlphaInfo.none.rawValue),
          let bytes = ctx.data?.assumingMemoryBound(to: UInt8.self) else { return 0 }
    ctx.interpolationQuality = .medium
    ctx.draw(cg,in:CGRect(x:0,y:0,width:12,height:12))
    let light = (0..<144).reduce(0.0) { $0 + Double(bytes[$1]) } / (144 * 255)
    return min(0.66,max(0,(light - 0.40) * 1.1))
  }
}
struct CinematicBackdrop:View {
  let p:Player
  let look:Look
  @Environment(\.colorSchemeContrast) private var contrast
  var body:some View {
    let style=p.styles.style
    GeometryReader { g in
      Sleeve(p:p).frame(width:g.size.width,height:g.size.height).clipped()
        .overlay(Color.black.opacity(max(contrast == .increased ? 0.72:0,0.54+0.46*style.dim)))
        .overlay {
          if style.gradient {
            let tint=style.colours(accent:p.accent,theme:look.lyricTint,contrast:false)[1]
            LinearGradient(colors:[tint.color.opacity(0.16),.clear,.black.opacity(0.12)],startPoint:.topLeading,endPoint:.bottomTrailing)
          }
        }
    }.allowsHitTesting(false).accessibilityHidden(true)
  }
}

// A small, track-specific field behind the Scarrlett controls. Only the four
// interior points drift, so the window edges stay pinned during playback.
struct SleeveLights: View {
  let accent:Int
  let secondary:Int?
  let seed:Int
  let moving:Bool
  @State private var elapsed=0.0
  @State private var origin=Date.now

  static func colors(_ primary:Int,_ secondary:Int?,_ seed:Int) -> [Color] {
    func hsb(_ rgb:Int) -> (Double,Double) {
      let c=NSColor(srgbRed:Double(rgb>>16)/255,green:Double(rgb>>8&255)/255,blue:Double(rgb&255)/255,alpha:1)
        .usingColorSpace(.deviceRGB)!
      return (c.hueComponent,c.saturationComponent)
    }
    let (h,s)=hsb(primary)
    let (other,sat)=hsb(secondary ?? primary)
    let distance=min(abs(h-other),1-abs(h-other))
    let base=s<0.09 ? Double(seed%36)/36:h
    let offset=0.105+Double(seed%11)/100
    let companion=distance>0.09 && sat>0.16 ? other:base+(seed%2==0 ? offset : -offset)
    func tone(_ hue:Double,_ light:Double,_ saturation:Double) -> Color {
      Color(hue:(hue+1).truncatingRemainder(dividingBy:1),saturation:saturation,brightness:light)
    }
    let dusk=tone(base,0.17,0.69),ink=tone(companion,0.105,0.52)
    let glow=tone(base,0.89,min(0.89,max(0.48,s)))
    let edge=tone(companion,0.73,min(0.87,max(0.58,sat)))
    let pearl=tone(base,0.94,0.29)
    let mid=tone(base,0.48,0.75)
    let shade=tone(companion,0.39,0.79)
    return [mid,glow,dusk,shade, dusk,pearl,shade,edge, shade,mid,ink,dusk, edge,dusk,mid,ink]
  }

  var body:some View {
    let palette=Self.colors(accent,secondary,seed)
    let phase=Double(seed%97)*0.065
    TimelineView(.animation(minimumInterval:1.0/20,paused:!moving)) { clock in
      let time=elapsed+(moving ? max(0,clock.date.timeIntervalSince(origin)):0)
      let x=Float(sin(phase+time*0.24))*0.12
      let y=Float(cos(phase+time*0.19))*0.13
      let points:[SIMD2<Float>]=[
        [0,0],[0.33,0],[0.67,0],[1,0],
        [0,0.33],[0.28+x,0.29+y],[0.69+y,0.34-x],[1,0.33],
        [0,0.67],[0.32-y,0.71+x],[0.70-x,0.67-y],[1,0.67],
        [0,1],[0.33,1],[0.67,1],[1,1]
      ]
      MeshGradient(width:4,height:4,points:points,colors:palette)
    }
    .onChange(of:moving) { _,running in
      if running {origin=Date.now} else {elapsed+=max(0,Date.now.timeIntervalSince(origin))}
    }.allowsHitTesting(false).accessibilityHidden(true)
  }
}

struct Aura: View {
  @AppStorage("flatBackdrop") private var flat=false
  let p: Player
  let look: Look
  var nowPlaying=false
  var miniature=false
  var browsing=false
  @AppStorage("motion") var motion=true
  @AppStorage("brightness") var brightness=0.78
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @Environment(\.accessibilityReduceTransparency) var solid
  @Environment(\.colorSchemeContrast) var contrast
  @State private var visible=false
  @State private var economise=ProcessInfo.processInfo.economise
  @State private var displayed:NSImage?
  @State private var coverDim = 0.0
  private var wavesMoving:Bool { animate && (p.playing || (p.info == nil && art == nil)) }
  private var animate:Bool { visible && motion && !reduceMotion && !economise && !miniature }
  private var waveEdges:LinearGradient {
    LinearGradient(stops:[
      .init(color:.clear,location:0), .init(color:.black,location:0.14),
      .init(color:.black,location:0.86), .init(color:.clear,location:1)
    ],startPoint:.leading,endPoint:.trailing)
  }
  private var wash:LinearGradient {
    let ink=Color(rgb:p.accent)
    let edge=Color(rgb:p.secondaryTint ?? p.accent)
    return LinearGradient(colors:[ink.opacity(0.59),ink.opacity(0.08),.black.opacity(0.14),edge.opacity(0.84)],
      startPoint:.topLeading,endPoint:.bottomTrailing)
  }
  private var art:NSImage? { displayed }
  private var lights:Bool { look == .original && p.info != nil && !miniature }
  private var lightSeed:Int {
    (p.uri ?? p.info?.key ?? "").utf8.reduce(0){($0*31+Int($1))%65521}
  }
  var body: some View {
    GeometryReader { geo in
      let w=geo.size.width, h=geo.size.height
      ZStack {
        Color(rgb:0x050304)
        if !flat && art == nil && !lights {
          CrimsonSilk(moving:wavesMoving,interval:max(1.0/30,p.lyricInterval ?? 0))
            .frame(width:w/2,height:h/2).drawingGroup(opaque:true)
            .scaleEffect(2).frame(width:w,height:h)
            .saturation(p.info == nil || p.accent==0xf07b70 ? 1:0.12)
            .colorMultiply(p.info == nil ? .white:Color(rgb:p.accent))
            .mask { if p.info == nil { Color.white } else { waveEdges } }
          if p.info != nil {
            wash
          }
          Color.black.opacity(max(0,min(0.29,(0.78-brightness)*0.48)))
        }
        if !flat, !lights, let art {
          ZStack {
            Color(rgb:0x050304)
            if solid || economise {
              wash
            } else {
              // Keep the blurred cover centred with a fixed margin on every edge.
              Image(nsImage:art).resizable().scaledToFill().overlay(Color(rgb:p.accent).opacity(0.09))
                .frame(width:w/4,height:h/4).clipped()
                .blur(radius:min(15,w*0.016),opaque:true).saturation(1.65)
                .drawingGroup(opaque:true).scaleEffect(4.8)
                .id(ObjectIdentifier(art)).transition(.opacity)

              wash.opacity(0.92)
              if !miniature {
                // The ambient mesh contains only broad waves. Keep its animated
                // render target small even on Retina and full-screen displays.
                CrimsonSilk(moving:wavesMoving,interval:max(1.0/30,p.lyricInterval ?? 0))
                  .frame(width:w/4,height:h/4).saturation(0)
                  .drawingGroup(opaque:true).scaleEffect(4.4).frame(width:w,height:h)
                  .mask(waveEdges)
                  .blendMode(.screen).opacity(0.24).allowsHitTesting(false)
              }
            }
            if look == .poster {
              Image(nsImage:art).resizable().scaledToFill().overlay(Color(rgb:p.accent).opacity(0.09)).frame(width:w*0.62,height:h).clipped()
                .mask(LinearGradient(colors:[.black,.black,.clear],startPoint:.leading,endPoint:.trailing))
                .frame(width:w,alignment:.leading)
            }
            LinearGradient(colors:[.black.opacity(0.18),.black.opacity(0.06),.black.opacity(0.48)],startPoint:.top,endPoint:.bottom)
            Color.black.opacity(max(contrast == .increased ? 0.64:0,1-brightness,coverDim))
          }.saturation(look == .spicy ? 0.1:1)
            .transition(.opacity)
        }
        if lights && !flat {
          let seed=lightSeed
          SleeveLights(accent:p.artworkTint,secondary:p.secondaryTint,seed:seed,moving:wavesMoving && !solid)
            .frame(width:w/4,height:h/4).drawingGroup(opaque:true).scaleEffect(4.05)
            .frame(width:w,height:h).clipped()
            .id(seed).transition(.opacity)
          LinearGradient(colors:[.black.opacity(0.22),.black.opacity(0.34),.black.opacity(0.61)],startPoint:.top,endPoint:.bottom)
          Color.black.opacity(max(contrast == .increased ? 0.64:0,1-brightness))
        }
        if browsing && !nowPlaying && art != nil {Color.black.opacity(0.31)}
        if nowPlaying {
          let s=p.styles.style
          Color.black.opacity(s.dim)
          if s.gradient {
            let tint=s.colours(accent:p.accent,theme:look.lyricTint,contrast:false)[1]
            LinearGradient(colors:[tint.color.opacity(0.16),.clear,.black.opacity(0.12)],startPoint:.topLeading,endPoint:.bottomTrailing)
          }
        }
      }.frame(width:w,height:h).clipped()
        .background(VisibilityProbe(visible:$visible))
        .animation(animate ? .easeInOut(duration:0.52):nil,value:art)
        .animation(animate ? .easeInOut(duration:0.72):nil,value:lightSeed)
        .animation(animate ? .easeInOut(duration:0.6):nil,value:p.artworkTint)
        .onReceive(NotificationCenter.default.publisher(for:ProcessInfo.thermalStateDidChangeNotification)) { _ in economise=ProcessInfo.processInfo.economise }
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in economise=ProcessInfo.processInfo.economise }
        .task(id:p.cover) {
          if p.cover == nil && displayed != nil && p.info != nil {
            try? await Task.sleep(for:.milliseconds(1250))
          }
          if !Task.isCancelled {
            coverDim = CoverContrast.dim(p.cover)
            displayed=p.cover
          }
        }
    }.ignoresSafeArea()
  }
}

struct PlaybackCredit:View {
  let p:Player
  let song:SongInfo
  var album=false
  private var track:LikedTrack? { p.current?.uri == p.uri && p.current?.song == song ? p.current:nil }
  private func link(_ text:String,_ id:String?) -> some View {
    Button {
      p.browser.openCredit(album ? .album:.artist,title:text,id:id,track:track)
    } label: {
      Text(text).lineLimit(1).contentShape(Rectangle())
    }.buttonStyle(.plain).help((album ? "Go to Album · ":"Go to Artist · ")+text)
  }
  var body:some View {
    if album {
      link(song.album,track?.albumID)
    } else if let credits=track?.artists, !credits.isEmpty {
      HStack(spacing:3) {
        ForEach(credits) { credit in
          if credit.id != credits.first?.id { Text("&") }
          link(credit.name,credit.id)
        }
      }
    } else {
      link(song.artist,track?.artistID)
    }
  }
}

struct Album: View {
  let p: Player
  let side: CGFloat
  let look: Look
  let art:Namespace.ID
  @Environment(\.accessibilityReduceMotion) var reduce
  var body: some View {
    VStack(alignment: look == .material ? .center : .leading, spacing: 17) {
      if look == .record {
        ZStack {
          Circle().fill(.black.gradient)
          ForEach(0..<14, id: \.self) { i in
            Circle().inset(by: side * (0.018 + Double(i) * 0.013)).stroke(
              .white.opacity(0.125), lineWidth: 0.6)
          }
          Sleeve(p: p).frame(width: side * 0.61, height: side * 0.61).clipShape(Circle())
            .rotationEffect(.degrees(reduce ? 0 : p.time * 9))
          Circle().fill(.black).frame(width: side * 0.05)
        }.frame(width: side, height: side).shadow(radius: 18, y: 12)
      } else if look == .poster && p.cover != nil {
        Spacer().frame(height: side)
      } else {
        let frame = RoundedRectangle(
          cornerRadius: look == .material ? 4 : side * 0.055, style: .continuous)
        Sleeve(p:p).matchedGeometryEffect(id:"cover",in:art).frame(width:side,height:side).clipShape(frame)
          .overlay(frame.strokeBorder(.white.opacity(0.18), lineWidth: 1))
          .shadow(color: .black.opacity(0.32), radius: 23, y: 15)
      }
      VStack(alignment: look == .material ? .center : .leading, spacing: 4) {
        Text(p.info?.title ?? "").font(.system(size: 24, weight: .bold)).lineLimit(1)
        if let song=p.info {
          PlaybackCredit(p:p,song:song).font(.system(size:16,weight:.medium)).opacity(0.72)
          if !song.album.isEmpty {
            PlaybackCredit(p:p,song:song,album:true).font(.system(size:13,weight:.medium)).opacity(0.60)
          }
        }
      }.id(p.uri ?? p.info?.key).transition(.opacity).frame(maxWidth: .infinity, alignment: look == .material ? .center : .leading)
    }.frame(width: side).animation(reduce ? nil:.easeOut(duration:0.25),value:p.uri)
  }
}

enum Palette {
  static let gold=0xc6534d
  static var champagne:Color {Color(rgb:0xf07b70)}
  static func migrate(_ defaults:UserDefaults) {
    guard !defaults.bool(forKey:"accentMigrated130") else{return}
    if defaults.integer(forKey:"profileAccent")==0xff4278 {
      defaults.set(0xff4278,forKey:"previousAccent")
      defaults.set(gold,forKey:"profileAccent")
    }
    defaults.set(true,forKey:"accentMigrated130")
  }
}
