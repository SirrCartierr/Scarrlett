import SwiftUI

extension Look {
  var lyricTint:Int {
    switch self {
    case .original:0xffb4cf
    case .spicy:0xff9978
    case .soft:0xffedd2
    case .record:0xc4caff
    case .poster:0xffe593
    case .material:0xadf2ee
    }
  }
}
extension ProcessInfo {
  var economise:Bool { isLowPowerModeEnabled || thermalState == .serious || thermalState == .critical }
}

struct PaintedVerse:View {
  let p:Player
  let verse:TypesetVerse
  let s:LyricStyle
  let colours:[LyricStyle.Tone]
  let active:Bool
  let effects:Bool
  let end:Double
  var cinematic=false
  var distance=0
  @Environment(\.colorSchemeContrast) private var contrast
  private var timed:Bool { active && s.highlight == "Timed" && !verse.original.fragments.isEmpty }
  private func paint(_ shape:LyricShape,_ tone:LyricStyle.Tone,_ alpha:Double,_ t:Double,primary:Bool)->some View {
    let sweep=primary && active && s.highlight=="Timed" && !shape.fragments.isEmpty
    let ink=sweep ? colours[1]:tone
    let finish=verse.line.finish ?? shape.cues.last?.stop ?? end
    let decay=min(1,max(0,(finish-t)/0.52))
    let halo=active && primary && effects ? s.glow*decay*ink.opacity*(s.highlight=="Quiet" ? 0.25:1):0
    let outline=ink.light < 0.46 ? Color.white:Color.black
    let strength=(contrast == .increased ? 1.0:0.74)*alpha*(sweep ? 1:tone.opacity)
    let pad:CGFloat=18
    return Canvas { context,_ in
      context.translateBy(x:pad,y:pad)
      func render(_ ctx:inout GraphicsContext,_ litOnly:Bool) {
        ctx.withCGContext { cg in
          if sweep {
            shape.sing(cg,at:t,quiet:cinematic ? LyricStyle.Tone(0xffffff,0.5):s.preset == .scarrlett && s.source == "Album" ? LyricStyle.Tone(0xffffff,0.54):colours[0],bright:ink,lift:effects ? s.lift:0,litOnly:litOnly)
          } else {
            shape.draw(cg,tone.ink,alpha:tone.opacity*alpha)
          }
        }
      }
      if halo>0 {
        context.drawLayer { layer in
          layer.addFilter(.shadow(color:ink.color.opacity(halo),radius:2+9*s.glow,options:.shadowOnly))
          render(&layer,true)
        }
      }
      render(&context,false)
    }.frame(width:shape.width+2*pad,height:shape.height+2*pad)
      .shadow(color:s.preset == .scarrlett && s.glow==0 ? .clear:outline.opacity(strength),radius:contrast == .increased ? 0.95:1.6,y:0.7)
      .frame(width:shape.width,height:shape.height)
  }
  var body:some View {
    let reading=s.reading(for:verse.line.language)
    // Leave upcoming syllables neutral so the artwork-coloured sweep remains legible.
    let primary=colours[s.role(distance:active ? 0:distance)]
    let secondaryOpacity=active ? 1.0:0.65
    VStack(spacing:3) {
      if active && (timed || (effects && s.glow>0)) {
        TimelineView(.animation(minimumInterval:effects ? p.lyricInterval:1/30,paused:!p.playing)) { _ in
          paint(verse.original,primary,1,p.displayTime,primary:true)
        }
      } else {
        paint(verse.original,primary,1,0,primary:true)
      }
      if let roman=verse.roman,reading=="Both" || reading=="Pronunciation" {
        if active && s.highlight=="Timed" && !roman.fragments.isEmpty {
          TimelineView(.animation(minimumInterval:effects ? p.lyricInterval:1/30,paused:!p.playing)){ _ in
            paint(roman,colours[4],s.romanAlpha,p.displayTime,primary:true)
          }
        } else {
          paint(roman,colours[4],s.romanAlpha*secondaryOpacity,0,primary:false)
        }
      }
      if let translation=verse.translation,(reading=="Both" && !verse.sameCompanions) || reading=="Translation" {
        paint(translation,colours[4],s.translationAlpha*secondaryOpacity,0,primary:false)
      }
    }.fixedSize()
  }
}

private struct LyricTarget:Equatable {
  let id:UUID
  let line:Int
  let seek:Int
  let y:CGFloat
  let row:Int?
}

// ScrollPosition only observes frame updates in this modifier. The expensive
// lyric tree and the editor don't need to redraw at the rate of the scroll.
@MainActor @Observable private final class LyricFollower {
  var position=ScrollPosition(edge:.top)
  @ObservationIgnored var offset:CGFloat=0
  @ObservationIgnored private var pending:Task<Void,Never>?
  func cancel() { pending?.cancel();pending=nil }
  func move(to y:CGFloat,style:LyricStyle,duration:Double,high:Bool=false) {
    cancel()
    let from=offset
    // Coalesce simultaneous follow, layout and cue changes. Writing the
    // position twice in one SwiftUI update can re-enter layout on macOS.
    pending=Task { [weak self] in
      guard !Task.isCancelled else { return }
      guard duration>0,abs(from-y)>0.5 else { self?.position.scrollTo(y:y.rounded());return }
      let spring=Spring(duration:duration,bounce:style.bounce)
      let start=ProcessInfo.processInfo.systemUptime
      while !Task.isCancelled {
        let t=ProcessInfo.processInfo.systemUptime-start
        guard t<duration else { self?.position.scrollTo(y:y.rounded());return }
        let x=t/duration
        let amount:Double = switch style.easing {
        case "Soft": x*x*(3-2*x)
        case "Precise": 1-pow(1-x,3)
        default: spring.value(fromValue:0.0,toValue:1.0,initialVelocity:0.0,time:t)
        }
        self?.position.scrollTo(y:from+(y-from)*amount)
        try? await Task.sleep(for:.milliseconds(high ? 7:16))
      }
    }
  }
}
private struct FollowPosition:ViewModifier {
  @Bindable var follower:LyricFollower
  func body(content:Content)->some View {
    content.scrollPosition($follower.position)
      .onScrollGeometryChange(for:CGFloat.self,of:{ $0.contentOffset.y }) { _,y in follower.offset=y }
  }
}
private struct CueSampler:View {
  let p:Player
  var body:some View {
    TimelineView(.animation(minimumInterval:p.lyricInterval,paused:!p.playing)) { _ in
      let t=p.displayTime
      Color.clear.onChange(of:p.lineIndex(at:t)) { p.locate(at:t) }
    }.frame(width:1,height:1).allowsHitTesting(false).accessibilityHidden(true)
  }
}

// Measure in the scroll content's fixed space. Resolve a wrapped row only for
// oversized timed text, using the same shape and audio clock as its highlight.
private struct LyricMarker:View {
  let p:Player
  let shape:LyricShape
  let space:Namespace.ID
  let id:UUID
  let index:Int
  let seek:Int
  let height:CGFloat
  let anchor:CGFloat
  @Binding var target:LyricTarget?

  var body:some View {
    if shape.height>height && !shape.fragments.isEmpty {
      TimelineView(.animation(minimumInterval:p.lyricInterval,paused:!p.playing)) { _ in
        marker(row:shape.row(at:p.displayTime))
      }
    } else {
      marker(row:nil)
    }
  }

  private func marker(row:Int?)->some View {
    let rowCentre=row.map { shape.rows[$0].midY }
    let primary=min(height,shape.height)*anchor
    return Color.clear.onGeometryChange(for:LyricTarget.self) { marker in
      let rect=marker.frame(in:.named(space))
      // Include pronunciation and translation when they fit. Otherwise
      // keep the primary text visible even with a very long translation.
      let focus=rowCentre ?? (rect.height>height ? primary:rect.height*anchor)
      return LyricTarget(id:id,line:index,seek:seek,
        y:max(0,rect.minY+focus-height*anchor),row:row)
    } action:{ next in
      guard next.id==p.sheetID,next.seek==p.seekNumber,
            next.line==(p.active ?? 0) else { return }
      target=next
    }
  }
}

private struct VerseButton:View {
  let p:Player
  let verse:TypesetVerse
  let s:LyricStyle
  let colours:[LyricStyle.Tone]
  let distance:Int
  let end:Double
  let plain:Bool
  let effects:Bool
  var cinematic=false
  let jump:()->Void
  @State private var over=false
  var body:some View {
    let active=plain || distance==0
    let bright=active
    let inactive=s.highlight=="Quiet" ? 0.68:0.91
    let text=PaintedVerse(p:p,verse:verse,s:s,colours:colours,active:active,effects:effects && !plain,end:end,cinematic:cinematic,distance:distance)
    Group {
      if plain { text.accessibilityLabel(verse.line.words).textSelection(.disabled) }
      else {
        Button(action:jump) {
          text.frame(maxWidth:.infinity).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(verse.line.words.isEmpty ? "Instrumental":verse.line.words)
          .contextMenu {
            Button("Sync this line to now") {
              p.adjust(p.offset + verse.line.time - p.displayTime)
            }
            Button("Show lyrics 0.1 s later") { p.adjust(p.offset-0.1) }
            Button("Show lyrics 0.1 s earlier") { p.adjust(p.offset+0.1) }
            Button("Reset song timing") { p.adjust(0) }
          }
          .accessibilityHint("Jump to this lyric").onHover { over=$0 }.brightness(over ? 0.07:0)
      }
    }
    .overlay(alignment:.leading) {
      if active && !plain && s.preset == .scarrlett && s.source=="Album" {
        Capsule().fill(colours[1].color).frame(width:3,height:22)
          .offset(x:-9).allowsHitTesting(false).accessibilityHidden(true)
      }
    }
    .opacity(bright ? 1:inactive*(abs(distance) <= 1 ? 1:0.73))
    .scaleEffect(bright || !effects ? 1:1-s.scale*(s.highlight=="Quiet" ? 0.5:1))
    .blur(radius:bright || !effects ? 0:s.blur)
    .animation(effects && s.fade>0 && !(active && s.highlight=="Timed" && !verse.original.fragments.isEmpty) ? .easeOut(duration:min(s.fade,max(0.05,(end-verse.line.time)*0.7))):nil,value:distance)
  }
}

struct Karaoke:View {
  let p:Player
  let look:Look
  var cinematic=false
  var preview=false
  var owner:Player?=nil
  @Namespace private var page
  @State private var follower=LyricFollower()
  @State private var target:LyricTarget?
  @State private var jumpTo:Int?
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.accessibilityReduceTransparency) private var solid
  @Environment(\.colorSchemeContrast) private var contrast
  // A temporary user scroll and the saved Manual preference have different lifetimes.
  @State private var browsing=false
  @State private var interacting=false
  @State private var resume:Task<Void,Never>?
  private struct Request:Equatable {
    let track:UUID
    let types:LyricTypes
  }
  private struct Layout {
    let request:Request
    let rows:[TypesetVerse]
  }
  @State private var layout:Layout?
  @State private var economical=ProcessInfo.processInfo.economise
  private var style:LyricStyle {
    var s = (owner ?? p).styles.style
    if cinematic {
      s.alignment = "Centre"
      s.placement = "Centre"
      s.source = "Fixed"
      s.tones = [1.0,1.0,0.46,0.34,0.78].map { LyricStyle.Tone(0xffffff,$0) }
      s.glow = 0
      s.weight = "Heavy"
      s.size *= 0.72
      s.gap = 0.61
      s.scale = 0
    }
    return s
  }
  private var effects:Bool { style.effectsAllowed(reduce:reduced,economical:economical) }
  private func endBrowsing() {
    resume?.cancel()
    resume=nil
    interacting=false
    browsing=false
  }

  private func settle() {
    resume?.cancel()
    let delay=style.idle
    guard browsing,!interacting,style.follow != "Manual",delay>0 else { return }
    let sheet=p.sheetID
    resume=Task {
      do { try await Task.sleep(for:.seconds(delay)) } catch { return }
      guard !Task.isCancelled,sheet==p.sheetID,browsing,!interacting,
            style.follow != "Manual",style.idle==delay else { return }
      browsing=false
      resume=nil
      move(animated:true)
    }
  }

  private func resumeFollowing() {
    endBrowsing()
    if style.follow=="Manual" {
      let book=(owner ?? p).styles
      book.style.follow=LyricStyle.defaultFollow
      // Preview changes are part of the editor's Done/Cancel transaction.
      if !preview { book.commit() }
      // The mode change will perform the single reposition.
    } else {
      move(animated:true)
    }
  }

  private func move(animated:Bool,force:Bool=false,wrappedRow:Bool=false) {
    guard let target,target.id==p.sheetID,target.seek==p.seekNumber,
          target.line == (p.active ?? 0),let verses=layout?.rows,verses.indices.contains(target.line),
          force || (!browsing && style.follow != "Manual") else { return }
    let i=target.line
    let gap=i+1 < verses.count ? verses[i+1].line.time-verses[i].line.time:2
    let travel=min(style.travelTime(gap),(owner ?? p).styles.options.quick ? 0.12:2)
    let duration=wrappedRow ? min(0.18,travel) : travel
    follower.move(to:target.y,style:style,duration:animated && effects ? duration:0,high:p.lyricInterval==nil)
  }

  var empty:some View {
    VStack(alignment:.leading,spacing:14) {
      if p.sheet.status==LyricSheet.loading {
        HStack(spacing:9) {
          ProgressView().controlSize(.small)
          Text(p.sheet.status).font(.headline)
        }
      } else {
        Text(p.sheet.status.isEmpty ? "Lyrics":p.sheet.status).font(.title2.bold())
      }
      if p.streaming && !p.online {
        Text("Look up this recording with the enabled services in Settings → Lyrics.").foregroundStyle(.secondary)
        Button("Enable online lyrics") { p.online=true }.buttonStyle(.glassProminent)
      } else if p.streaming && p.sheet.status != LyricSheet.loading {
        Button("Try again",action:p.search).buttonStyle(.glass).disabled(p.findingLyrics)
      }
      if p.source != "Preview" { Button("Import LRC or TTML…",action:p.importLyrics).buttonStyle(.glass) }
    }.frame(maxWidth:340,maxHeight:.infinity,alignment:.leading)
  }
  var body:some View {
    let s=style
    // Read the completed layout in body even while the sheet is empty.
    // A fast cache hit can arrive before GeometryReader has observed any
    // of the lyric state. Publish identity and rows in a single update.
    let sheet=p.sheet
    let id=p.sheetID
    let generation=p.selectionID
    let ready=layout
    GeometryReader { geo in
      let key=LyricTypes(id,width:geo.size.width,style:s,preview:preview,options:(owner ?? p).styles.options,companionID:p.companionID)
      let request=Request(track:generation,types:key)
      let colours=s.colours(accent:(owner ?? p).accent,theme:look.lyricTint,contrast:contrast == .increased)
      let current=p.active ?? -1
      let plain=sheet.lines.isEmpty
      ZStack {
        if sheet.empty { empty }
        else if let ready,ready.request.track==generation,ready.request.types.id==id,!ready.rows.isEmpty {
          let verses=ready.rows
          Group {
            ScrollView {
              VStack(spacing:max(4,key.size*s.gap)) {
                ForEach(verses.indices,id:\.self) { i in
                  let row=verses[i]
                  let end=i+1<verses.count ? verses[i+1].line.time:max(p.duration,row.line.time+1)
                  VerseButton(p:p,verse:row,s:s,colours:colours,distance:max(-2,min(2,i-current)),end:end,plain:plain,effects:effects,cinematic:cinematic) {
                    endBrowsing()
                    if preview {
                      if owner !== p { p.time=row.line.time }
                    } else { p.seekLyric(row.line) }
                    if target?.line == i {
                      if preview { move(animated:false,force:true) }
                    } else { jumpTo=i }
                  }.allowsHitTesting(!preview || owner !== p).background {
                    if !plain,i==max(current,0) {
                      LyricMarker(p:p,shape:row.original,space:page,id:key.id,index:i,
                                  seek:p.seekNumber,height:geo.size.height,anchor:s.anchor.y,target:$target)
                    }
                  }.id(i)
                }
              }.padding(.vertical,plain ? 36:geo.size.height*0.8).frame(maxWidth:.infinity).coordinateSpace(name:page)
            }
            .modifier(FollowPosition(follower:follower))
            .scrollIndicators(.hidden)
            .mask(LinearGradient(stops:[.init(color:.clear,location:0),.init(color:.black,location:s.edge),
              .init(color:.black,location:1-s.edge),.init(color:.clear,location:1)],startPoint:.top,endPoint:.bottom))
            .background {
              if !plain {
                CueSampler(p:p)
              }
            }
            .onChange(of:target) { old,new in
              guard let next=new else { return }
              let first=old?.id != next.id
              let seek=old?.seek != next.seek
              let jump=jumpTo==next.line
              jumpTo=nil
              if first || seek || jump {
                // Explicit navigation supersedes any pending idle delay.
                // In Manual this is a single jump, not a change of preference.
                endBrowsing()
                move(animated:false,force:true)
              } else {
                let forward=old.map { next.line==$0.line+1 } ?? false
                let wrappedRow=old?.line==next.line && old?.row != next.row && next.row != nil
                move(animated:forward || wrappedRow,wrappedRow:wrappedRow)
              }
            }
            .onChange(of:effects) { if !effects { follower.cancel();move(animated:false) } }
            .onChange(of:s.follow) {
              endBrowsing()
              follower.cancel()
              move(animated:false)
            }
            .onChange(of:s.idle) { settle() }
            .onScrollPhaseChange { _,phase in
              guard !plain else { return }
              // Tracking alone can be a stationary touch. Programmatic
              // positioning and its idle events must not start a pause.
              switch phase {
              case .interacting:
                interacting=true
                browsing=true
                resume?.cancel()
                follower.cancel()
              case .idle where interacting:
                interacting=false
                settle()
              default: break // wait through momentum until idle
              }
            }
            .overlay(alignment:.bottom) {
              if !plain && (browsing || s.follow=="Manual") {
                Button(s.follow=="Manual" ? "Resume following":"Back to current line",
                       action:resumeFollowing)
                  .buttonStyle(.glass)
                  .help(s.follow=="Manual" ? "Switch to Glide and follow the current lyric":"Resume automatic lyric scrolling")
              }
            }
          }.transition(.asymmetric(insertion:.opacity,removal:.identity))
        } else { ProgressView().controlSize(.small) }
      }.frame(width:geo.size.width,height:geo.size.height)
        .clipped()
        .task(id:request) {
          guard !Task.isCancelled,p.sheetID==id,p.selectionID==generation else {return}
          let changed=layout?.request.track != generation || layout?.request.types.id != id
          if changed || sheet.empty {
            endBrowsing();follower.cancel()
            target=nil;jumpTo=nil;layout=nil
            follower.position.scrollTo(edge:.top)
          }
          guard !sheet.empty else {return}
          if !changed {await Task.yield()}
          guard !Task.isCancelled else {return}
          let rows=await (preview ? VerseLayout.sample:VerseLayout.shared).layout(key,sheet:sheet,style:s,prepared:p.companionRows)
          guard !Task.isCancelled,p.sheetID==id,p.selectionID==generation else {return}
          withAnimation(changed && effects ? .easeOut(duration:0.2):nil) {
            layout=Layout(request:request,rows:rows)
          }
        }
    }
    .onReceive(NotificationCenter.default.publisher(for:ProcessInfo.thermalStateDidChangeNotification)) { _ in economical=ProcessInfo.processInfo.economise }
    .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in economical=ProcessInfo.processInfo.economise }
    .onDisappear { endBrowsing();follower.cancel() }
  }
}
