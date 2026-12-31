import SwiftUI
import CoreText

// Keep runs intact. A cue may cover multiple shaped runs, scripts or wrapped
// rows. Split the colour mask, never the original attributed string.
struct LyricShape: @unchecked Sendable {
  struct Fragment {
    let cue:Int
    let logical:Int
    let row:Int
    var rect:CGRect
    let rtl:Bool
    var start=0.0
    var total=0.0
  }
  struct Row { let line:CTLine; let x:CGFloat; let baseline:CGFloat; let midY:CGFloat }
  let rows:[Row]
  let fragments:[Fragment]
  let cues:[Line.Cue]
  let height:CGFloat
  let width:CGFloat
  let rtl:Bool
  static func isRTL(_ text:String)->Bool {
    guard let letter=text.unicodeScalars.first(where:{CharacterSet.letters.contains($0)}) else { return false }
    switch letter.value {
    case 0x590...0x8ff,0xfb1d...0xfdff,0xfe70...0xfeff: return true
    default: return false
    }
  }
  static func font(_ face:String,_ size:CGFloat,_ weight:String)->NSFont {
    let w:NSFont.Weight = switch weight {
    case "Regular": .regular
    case "Medium": .medium
    case "Semibold": .semibold
    case "Heavy": .heavy
    default: .bold
    }
    let font=NSFont.systemFont(ofSize:size,weight:w)
    if face == "System" { return font }
    let design:NSFontDescriptor.SystemDesign = face == "Rounded" ? .rounded:face == "Serif" ? .serif:.monospaced
    if ["Rounded","Serif","Mono"].contains(face),let descriptor=font.fontDescriptor.withDesign(design) {
      return NSFont(descriptor:descriptor,size:size) ?? font
    }
    return NSFont(descriptor:NSFontDescriptor(fontAttributes:[.family:face,.traits:[NSFontDescriptor.TraitKey.weight:w]]),size:size) ?? font
  }
  init(_ text:String,cues:[Line.Cue]=[],width:CGFloat,size:CGFloat,style:LyricStyle,secondary:Bool=false,alignRTL:Bool?=nil) {
    self.cues=cues
    self.width=width
    rtl=Self.isRTL(text)
    let font=Self.font(secondary ? "System":style.face,size,secondary ? "Medium":style.weight)
    let paragraph=NSMutableParagraphStyle()
    paragraph.baseWritingDirection=rtl ? .rightToLeft:.leftToRight
    let attr=NSAttributedString(string:text,attributes:[.font:font,.paragraphStyle:paragraph,
      NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String):true])
    let typesetter=CTTypesetterCreateWithAttributedString(attr)
    let flush:Double = switch style.alignment {
    case "Centre":0.5
    case "Left":0
    case "Right":1
    default:(alignRTL ?? rtl) ? 1:0
    }
    var offset=0, y=CGFloat(2), rows=[Row](), pieces=[Fragment]()
    while offset < attr.length {
      var count=CTTypesetterSuggestLineBreak(typesetter,offset,Double(width))
      if count < 1 { count=(text as NSString).rangeOfComposedCharacterSequence(at:offset).length }
      let line=CTTypesetterCreateLine(typesetter,CFRange(location:offset,length:count))
      let x=CGFloat(CTLineGetPenOffsetForFlush(line,flush,width))
      var asc:CGFloat=0,desc:CGFloat=0,leading:CGFloat=0
      CTLineGetTypographicBounds(line,&asc,&desc,&leading)
      let bounds=CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
      asc=ceil(max(asc,bounds.maxY,font.ascender))
      desc=ceil(max(desc,-bounds.minY,-font.descender))
      let h=asc+desc+ceil(max(leading,0))+2
      if !cues.isEmpty {
        for run in CTLineGetGlyphRuns(line) as! [CTRun] {
          let n=CTRunGetGlyphCount(run)
          guard n > 0 else { continue }
          var indices=Array(repeating:0,count:n), pos=Array(repeating:CGPoint.zero,count:n), adv=Array(repeating:CGSize.zero,count:n)
          CTRunGetStringIndices(run,CFRange(),&indices)
          CTRunGetPositions(run,CFRange(),&pos)
          CTRunGetAdvances(run,CFRange(),&adv)
          var byCue=[Int:Fragment]()
          for g in 0..<n {
            guard let c=cues.firstIndex(where:{NSLocationInRange(indices[g],$0.range)}) else { continue }
            let box=CGRect(x:x+pos[g].x,y:y,width:adv[g].width,height:h)
            if let prior=byCue[c] { byCue[c]?.rect=prior.rect.union(box) }
            else { byCue[c]=Fragment(cue:c,logical:indices[g],row:rows.count,rect:box,rtl:CTRunGetStatus(run).contains(.rightToLeft)) }
          }
          pieces.append(contentsOf:byCue.values)
        }
      }
      rows.append(Row(line:line,x:x,baseline:y+asc,midY:y+h/2))
      offset+=count
      y+=h + (offset < attr.length ? style.spacing:0)
    }
    pieces.sort { $0.logical < $1.logical }
    var totals=Array(repeating:0.0,count:cues.count)
    for i in pieces.indices {
      let k=pieces[i].cue
      pieces[i].start=totals[k]; totals[k]+=pieces[i].rect.width
    }
    for i in pieces.indices { pieces[i].total=totals[pieces[i].cue] }
    self.rows=rows; fragments=pieces
    height=ceil(y+2)
  }
  func mask(at time:Double)->[CGRect] {
    fragments.compactMap { f in
      let amount=min(f.rect.width, cues[f.cue].fraction(time)*f.total-f.start)
      guard amount>0 else { return nil }
      var box=f.rect
      if f.rtl { box.origin.x=box.maxX-amount }
      box.size.width=amount
      return box
    }
  }
  func row(at time:Double)->Int {
    let i=fragments.last { f in
      time>=cues[f.cue].start && cues[f.cue].fraction(time)*f.total>=f.start
    }
    return i?.row ?? 0
  }

  // Colour the union of the glyphs once. The source-in operation preserves
  // antialiasing at a partially lit edge, including translucent custom inks.
  func sing(_ cg:CGContext,at t:Double,quiet:LyricStyle.Tone,bright:LyricStyle.Tone,lift:CGFloat,litOnly:Bool) {
    // Leave room for the sweep even if Active and Sung have the same RGB.
    let base=quiet.ink.copy(alpha:litOnly ? 0:quiet.opacity*0.66)!
    let lit=bright.ink.copy(alpha:bright.opacity)!
    let baseline = litOnly ? 0 : quiet.opacity*0.66
    let onset=bright.ink.copy(alpha:baseline + (bright.opacity-baseline)*0.05)!
    let bounds=CGRect(x:-16,y:-16,width:width+32,height:height+32)
    let current=cues.firstIndex { $0.start<t && ($0.stop ?? $0.start)>t }
    let rise:CGFloat=current.map{ CGFloat(sin(Double.pi*cues[$0].fraction(t)))*lift } ?? 0
    // Never separate connected cursive letters across an RTL run.
    let lifted=rise>0 ? fragments.filter { $0.cue==current && !$0.rtl }.map(\.rect):[]
    func render() {
      cg.beginTransparencyLayer(auxiliaryInfo:nil)
      draw(cg,NSColor.white.cgColor,alpha:1)
      cg.setBlendMode(.sourceIn)
      cg.beginTransparencyLayer(auxiliaryInfo:nil)
      cg.setBlendMode(.copy)
      cg.setFillColor(base);cg.fill(bounds)
      for f in fragments {
        let cue=cues[f.cue],fraction=cue.fraction(t)
        // Keep the unsung portion close to idle brightness. The sweep follows
        // media time linearly, including pauses, slow syllables and seeks.
        let singing=t>=cue.start && fraction<1
        let remainder=singing ? onset:base
        if singing {cg.setFillColor(onset);cg.fill(f.rect)}
        let amount=fraction*f.total-f.start
        guard amount>0,f.rect.width>0 else { continue }
        if amount>=f.rect.width-0.001 {
          cg.setFillColor(lit);cg.fill(f.rect)
        } else {
          let feather=min(10.0,amount*2,(f.rect.width-amount)*2)
          let edge=f.rtl ? f.rect.maxX-amount:f.rect.minX+amount
          let d=(f.rtl ? -1.0:1.0)*feather/2
          cg.saveGState();cg.clip(to:f.rect)
          if let ramp=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),colors:[lit,remainder] as CFArray,locations:nil) {
            cg.drawLinearGradient(ramp,start:CGPoint(x:edge-d,y:0),end:CGPoint(x:edge+d,y:0),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
          }
          cg.restoreGState()
        }
      }
      cg.endTransparencyLayer()
      cg.endTransparencyLayer()
    }
    if lifted.isEmpty { render();return }
    cg.saveGState();cg.addRect(bounds);cg.addRects(lifted);cg.clip(using:.evenOdd)
    render();cg.restoreGState()
    cg.saveGState();cg.translateBy(x:0,y:-rise);cg.clip(to:lifted)
    render();cg.restoreGState()
  }

  func draw(_ context:CGContext,_ color:CGColor,alpha:Double,mask:[CGRect]?=nil,lift:Double=0,bold:Bool=false) {
    context.saveGState()
    defer { context.restoreGState() }
    context.translateBy(x:0,y:-lift)
    if let mask { guard !mask.isEmpty else { return }; context.clip(to:mask) }
    context.setFillColor(color);context.setAlpha(alpha)
    if bold { context.setTextDrawingMode(.fillStroke);context.setStrokeColor(color);context.setLineWidth(0.75) }
    context.textMatrix = .identity
    context.scaleBy(x:1,y:-1)
    for row in rows {
      context.textPosition=CGPoint(x:row.x,y:-row.baseline)
      CTLineDraw(row.line,context)
    }
  }
}

struct LyricTypes:Equatable,Sendable {
  let id:UUID
  let width:Double
  let size:Double
  let face:String, weight:String, alignment:String
  let spacing:Double, romanSize:Double,translationSize:Double
  let companionID:UUID?
  let only:Bool
  let reading:String
  let overrides:[String:String]
  init(_ id:UUID,width:Double,style s:LyricStyle,preview:Bool=false,options:LyricPreferences = .init(),companionID:UUID?=nil) {
    self.companionID=companionID
    only=options.romanOnly
    reading=only ? s.reading:""
    overrides=only ? s.languages:[:]
    let factor=Double(max(50,min(175,options.secondary)))/100
    self.id=id
    self.width=max(80,floor(width*s.width)-8)
    size=(preview ? min(17,width*0.041):min(42,max(24,width*0.072)))*s.size
    face=s.face;weight=s.weight;alignment=s.alignment
    spacing=s.spacing;romanSize=s.romanSize*factor;translationSize=s.translationSize*factor
  }
}
struct TypesetVerse:Sendable {
  let line:Line
  let original:LyricShape
  let roman:LyricShape?
  let translation:LyricShape?
  let sameCompanions:Bool
  init(_ line:Line,_ k:LyricTypes,_ s:LyricStyle) {
    self.line=line
    sameCompanions = !line.translation.isEmpty && !line.pronunciation.isEmpty && LyricLanguage.comparable(line.translation)==LyricLanguage.comparable(line.pronunciation)
    original=LyricShape(line.words.isEmpty ? "•••":line.words,cues:line.cues,width:k.width,size:k.size,style:s)
    roman=line.pronunciation.isEmpty ? nil:LyricShape(line.pronunciation,cues:line.romanCues.map { cues in var r=line;r.words=line.pronunciation;r.syllables=cues;return r.cues } ?? [],width:k.width,size:k.size*k.romanSize,style:s,secondary:true,alignRTL:original.rtl)
    translation=line.translation.isEmpty ? nil:LyricShape(line.translation,width:k.width,size:k.size*k.translationSize,style:s,secondary:true,alignRTL:original.rtl)
  }
}

actor VerseLayout {
  static let shared=VerseLayout()
  static let sample=VerseLayout()
  private var prepared=[UUID:[Line]]()
  private var last:(LyricTypes,[TypesetVerse])?
  func lines(for id:UUID,sheet:LyricSheet)->[Line] {
    if let existing=prepared[id] { return existing }
    var lines=sheet.lines.isEmpty ? sheet.plainRows ?? []:sheet.lines
    if lines.isEmpty { lines=sheet.plain.components(separatedBy:.newlines).filter{!$0.isEmpty}.map { Line(time:0,words:$0) } }
    let rows=LyricLanguage.prepare(lines)
    if Task.isCancelled { return [] }
    if prepared.count >= 3 { prepared.removeAll(keepingCapacity:true) }
    if !rows.isEmpty {prepared[id]=rows}
    return rows
  }
  func layout(_ key:LyricTypes,sheet:LyricSheet,style:LyricStyle,prepared:[Line]=[]) -> [TypesetVerse] {
    guard !Task.isCancelled else {return []}
    if let last,last.0 == key,!last.1.isEmpty { return last.1 }
    var verses=[TypesetVerse]()
    for line in (prepared.isEmpty ? lines(for:key.id,sheet:sheet):prepared) {
      if Task.isCancelled { return [] }
      verses.append(TypesetVerse(line.displayed(only:key.only,style:style),key,style))
    }
    // lines(for:) returns an empty list if cancelled while detecting
    // languages. The loop then has no iterations to check cancellation.
    // Never let that transient result poison the next request for this key.
    guard !Task.isCancelled,!verses.isEmpty else {return []}
    last=(key,verses)
    return verses
  }
}

extension LyricStyle.Tone {
  var ink:CGColor { CGColor(srgbRed:Double(rgb>>16)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255,alpha:1) }
}
