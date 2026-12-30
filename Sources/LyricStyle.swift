import SwiftUI
import NaturalLanguage
import Translation

struct LyricStyle: Codable, Equatable, Sendable {
  enum Preset:String,CaseIterable,Codable {
    case scarrlett="Scarrlett", velvet="Velvet", pulse="Pulse", afterglow="Afterglow", ink="Ink", parallel="Parallel", garnet="Garnet"
  }
  struct Tone:Codable,Equatable {
    var rgb:Int
    var opacity:Double
    init(_ rgb:Int=0xffffff,_ opacity:Double=1) { self.rgb=rgb; self.opacity=opacity }
    var color:Color { Color(red:Double(rgb>>16)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255) }
    var light:Double {
      let r=Double(rgb>>16)/255, g=Double((rgb>>8)&255)/255, b=Double(rgb&255)/255
      return 0.213*r + 0.715*g + 0.072*b
    }
  }
  var preset = Preset.scarrlett
  static let defaultFollow="Glide"
  static let defaultPlacement="Centre"
  var follow=Self.defaultFollow, placement=Self.defaultPlacement, easing="Spring", highlight="Timed"
  var travel=0.55, bounce=0.08, fade=0.26, idle=4.0, instant=false
  var lift=0.0, scale=0.06, glow=0.0, gradient=false, dim=0.21
  var source="Album", tones=[Tone(),Tone(0xffc2d4),Tone(0xffffff,0.73),Tone(0xffffff,0.47),Tone(0xffffff,0.85)]
  var face="System", weight="Bold", alignment="Natural", size=1.0
  var spacing=3.0, width=0.95, gap=0.42, edge=0.18, blur=0.0
  var romanSize=0.55, translationSize=0.55, romanAlpha=0.93, translationAlpha=0.93
  var reading="Both", languages=[String:String]()
  static let readings=["Original","Pronunciation","Translation","Both"]
  static func make(_ preset:Preset)->Self {
    var s=Self()
    s.preset=preset
    switch preset {
    case .scarrlett: break
    case .garnet:
      s.source="Fixed"; s.face="Rounded"; s.weight="Semibold"
      s.tones=[Tone(0xfff5f1),Tone(0xff8294),Tone(0xffe8e5,0.71),Tone(0xffc5c3,0.47),Tone(0xffd4bc,0.9)]
      s.travel=0.62; s.easing="Soft"; s.fade=0.32; s.lift=1.25
      s.gradient=true; s.glow=0.29; s.edge=0.16; s.scale=0.045
      s.gap=0.52; s.dim=0.36; s.romanSize=0.52; s.translationSize=0.61
    case .velvet:
      s.face="Rounded"; s.travel=0.92; s.bounce=0; s.fade=0.78; s.easing="Soft"
      s.source="Fixed"; s.tones[0]=Tone(0xffefd8); s.tones[1]=Tone(0xffd39a)
      s.tones[3]=Tone(0xffdfca,0.63); s.glow=0.14
    case .pulse:
      s.source="Fixed"; s.tones[1]=Tone(0xff73ac); s.tones[0]=Tone(0xffa4cc)
      s.lift=2; s.travel=0.24; s.easing="Precise"; s.scale=0; s.bounce=0
      s.fade=0.15; s.blur=0; s.glow=0.12; s.weight="Heavy"
    case .afterglow:
      s.glow=0.85; s.gradient=true; s.dim=0.43; s.travel=0.73; s.fade=0.48; s.blur=1
    case .ink:
      s.highlight="Quiet"; s.source="Fixed"; s.tones[3]=Tone(0xffffff,0.70)
      s.weight="Semibold"; s.bounce=0; s.easing="Precise"; s.scale=0; s.glow=0
      s.blur=0; s.dim=0.76; s.edge=0.06; s.travel=0.29; s.follow="Line"
    case .parallel:
      s.romanSize=0.64; s.translationSize=0.62; s.gap=0.68; s.size=0.91
      s.tones[4]=Tone(0xd5e3ff,0.9); s.blur=0; s.glow=0; s.scale=0; s.highlight="Line"
    }
    return s
  }
  var anchor:UnitPoint { .init(x:0.5,y:placement == "Top" ? 0.23:placement == "Lower" ? 0.7:0.5) }
  func travelTime(_ interval:Double)->Double {
    min(travel*(follow == "Line" ? 0.36:1),max(0.04,interval*0.78))
  }
  static func hex(_ input:String)->Int? {
    var digits=input.trimmingCharacters(in:.whitespacesAndNewlines)
    if digits.first == "#" { digits.removeFirst() }
    guard digits.count==6,digits.allSatisfy({$0.isHexDigit && $0.isASCII}) else { return nil }
    return Int(digits,radix:16)
  }
  func role(distance:Int)->Int { distance == 0 ? 0:distance<0 ? 3:2 }
  func reading(for language:String)->String { languages[language] ?? reading }
  func effectsAllowed(reduce:Bool,economical:Bool)->Bool { !instant && !reduce && !economical }

  // Fixed is a snapshot of what was on screen, including automatic inks.
  mutating func setPalette(_ name:String,accent:Int,theme:Int) {
    if name == "Fixed" { tones=colours(accent:accent,theme:theme,contrast:false) }
    source=name
  }
  mutating func setColour(_ rgb:Int,slot:Int,accent:Int,theme:Int) {
    guard tones.indices.contains(slot),(0...0xffffff).contains(rgb) else { return }
    setPalette("Fixed",accent:accent,theme:theme)
    tones[slot].rgb=rgb
  }
  mutating func resetVisuals(_ preset:Preset) {
    let previous=self
    self = .make(preset)
    languages=previous.languages
    reading=previous.reading
  }
  // Keep the same v1 keys and meanings. Repair individual out-of-range
  // values without replacing the user's unrelated colour and layout choices.
  mutating func validate() {
    let base=Self.make(preset)
    let ranges:[(WritableKeyPath<Self,Double>,ClosedRange<Double>)]=[
      (\.size,0.65...1.75),(\.width,0.6...1),(\.edge,0...0.32),(\.gap,0.18...1.1),
      (\.spacing,0...18),(\.dim,0...1),(\.glow,0...1),(\.blur,0...2.5),(\.lift,0...3),
      (\.scale,0...0.12),(\.fade,0...1),(\.travel,0.1...1.4),(\.bounce,0...0.4),
      (\.romanSize,0.4...0.95),(\.translationSize,0.4...0.95),
      (\.romanAlpha,0.2...1),(\.translationAlpha,0.2...1)]
    for (key,range) in ranges where !range.contains(self[keyPath:key]) { self[keyPath:key]=base[keyPath:key] }
    if idle != 0 && !(1...15).contains(idle) { idle=base.idle }
    let options:[(WritableKeyPath<Self,String>,[String])]=[
      (\.highlight,["Timed","Line","Quiet"]),(\.placement,["Top","Centre","Lower"]),
      (\.easing,["Precise","Soft","Spring"]),(\.follow,["Glide","Line","Manual"]),
      (\.alignment,["Natural","Left","Centre","Right"]),(\.weight,["Regular","Medium","Semibold","Bold","Heavy"]),
      (\.reading,Self.readings),(\.source,["Album","Fixed","Follow app"])]
    for (key,choices) in options where !choices.contains(self[keyPath:key]) { self[keyPath:key]=base[keyPath:key] }
    if face.isEmpty || face.count>256 { face="System" }
    for i in tones.indices {
      if !(0...0xffffff).contains(tones[i].rgb) { tones[i].rgb=base.tones[i].rgb }
      if !(0.15...1).contains(tones[i].opacity) { tones[i].opacity=base.tones[i].opacity }
    }
    var overrides=[String:String]()
    for key in languages.keys.sorted() {
      let code=LyricLanguage.normalize(key)
      guard !code.isEmpty,let mode=languages[key],Self.readings.contains(mode) else { continue }
      if code == key || overrides[code] == nil { overrides[code]=mode }
    }
    languages=overrides
  }
  func colours(accent:Int,theme:Int,contrast:Bool) -> [Tone] {
    var result=tones
    if source != "Fixed" {
      result[1].rgb = source == "Album" ? accent:theme
      if preset == .scarrlett && source == "Album" {
        result[0].rgb=accent
        result[4].rgb=accent
      }
      if preset == .afterglow { result[0].rgb=result[1].rgb }
    }
    // Increased contrast strengthens glyph edges and the background, never the chosen opacity.
    return result
  }
}

@Observable @MainActor final class StyleBook {
  struct Collection:Codable, Equatable {
    var adaptiveVersion:Int?=1
    mutating func upgradeArtworkStyle() {
      guard adaptiveVersion == nil else{return}
      adaptiveVersion=1
      guard selected.isEmpty,style.preset == .scarrlett || style.preset == .garnet else{return}
      if style.source != "Album" || style.glow>0 || style.blur>0 {
        var key="Before 1.4.2"
        while saved[key] != nil {key+=" copy"}
        saved[key]=style
      }
      style.preset = .scarrlett
      style.source="Album"
      style.glow=0
      style.blur=0
      style.gradient=false
      style.tones=LyricStyle().tones
      playerAccentMode="art"
    }
    var playerAccentMode:String?
    var playerAccentRGB:Int?
    var options:LyricPreferences?
    var style=LyricStyle()
    var selected=""
    var saved=[String:LyricStyle]()
    var swatches=[0xff95b6,0xffedc3,0x81e8df,0xc8b3ff,0xffffff]
  }
  private let storage:UserDefaults
  private static let key="lyrics.styles.v1"
  @ObservationIgnored var onChange:((Collection,Collection)->Void)?
  var value:Collection {didSet {onChange?(oldValue,value)}}
  var options:LyricPreferences {
    get {value.options ?? LyricPreferences()}
    set {value.options=newValue}
  }
  var style:LyricStyle {
    get { value.style }
    set { value.style=newValue }
  }
  init(_ storage:UserDefaults = .standard) {
    self.storage=storage
    // A damaged saved entry must not invalidate the other v1 styles.
    if let data=storage.data(forKey:Self.key),
       let root=try? JSONSerialization.jsonObject(with:data) as? [String:Any] {
      func decode(_ raw:Any?) -> LyricStyle? {
        guard let obj=raw as? [String:Any],!obj.isEmpty else { return nil }
        let preset=LyricStyle.Preset(rawValue:obj["preset"] as? String ?? "") ?? .scarrlett
        guard let template=try? JSONEncoder().encode(LyricStyle.make(preset)),
              var fields=try? JSONSerialization.jsonObject(with:template) as? [String:Any],
              !Set(obj.keys).isDisjoint(with:fields.keys) else { return nil }
        fields.merge(obj) { _,new in new }
        fields["preset"]=preset.rawValue
        guard let bytes=try? JSONSerialization.data(withJSONObject:fields),
              var style=try? JSONDecoder().decode(LyricStyle.self,from:bytes),style.tones.count==5 else { return nil }
        style.validate()
        return style
      }
      var recovered=Collection()
      recovered.adaptiveVersion=root["adaptiveVersion"] as? Int
      recovered.playerAccentMode=root["playerAccentMode"] as? String
      recovered.playerAccentRGB=root["playerAccentRGB"] as? Int
      if let options=root["options"],let bytes=try? JSONSerialization.data(withJSONObject:options) {
        recovered.options=try? JSONDecoder().decode(LyricPreferences.self,from:bytes)
      }
      if let saved=root["saved"] as? [String:Any] {
        for (key,obj) in saved where !key.isEmpty { recovered.saved[key]=decode(obj) }
      }
      if let key=root["selected"] as? String,let selected=recovered.saved[key] {
        recovered.selected=key; recovered.style=selected
      }
      if let active=decode(root["style"]) { recovered.style=active }
      if let list=root["swatches"] as? [Int] {
        var seen=Set<Int>()
        recovered.swatches=Array(list.filter{ (0...0xffffff).contains($0) && seen.insert($0).inserted }.prefix(12))
      }
      value=recovered
    } else {
      var s=LyricStyle()
      s.size=storage.object(forKey:"size") as? Double ?? 1
      let roman=storage.object(forKey:"roman") as? Bool ?? true
      let translation=storage.object(forKey:"translated") as? Bool ?? true
      s.reading=roman ? (translation ? "Both":"Pronunciation"):(translation ? "Translation":"Original")
      if storage.object(forKey:"words") as? Bool == false { s.highlight="Line" }
      switch storage.string(forKey:"look") {
      case "Apple Music": s.face="Rounded"; s.blur=1.15
      case "Material": s.weight="Medium"
      case "Spicy": s.alignment="Right"
      default: break
      }
      s.validate()
      value=Collection(style:s)
    }
  }
  private func rememberNamedEdit() {
    if !value.selected.isEmpty { value.saved[value.selected]=style }
  }
  func saveSwatch(_ rgb:Int) {
    guard (0...0xffffff).contains(rgb) else { return }
    // Compute the new list before modifying the observable collection.
    // The resolved tone also reads this collection.
    let others=value.swatches.filter { $0 != rgb }
    value.swatches=[rgb]+others.prefix(11)
  }
  func apply(_ preset:LyricStyle.Preset) {
    rememberNamedEdit()
    value.selected=""
    style.resetVisuals(preset)
  }
  func select(_ name:String) {
    guard name != value.selected,let saved=value.saved[name] else { return }
    rememberNamedEdit()
    value.selected=name; style=saved
  }
  func available(_ raw:String)->Bool {
    let name=raw.trimmingCharacters(in:.whitespacesAndNewlines)
    let used=Array(value.saved.keys)+LyricStyle.Preset.allCases.map{$0.rawValue}
    return !name.isEmpty && !used.contains{ $0.caseInsensitiveCompare(name) == .orderedSame }
  }
  func save(_ name:String,rename:Bool=false) {
    let name=name.trimmingCharacters(in:.whitespacesAndNewlines)
    guard available(name),!rename || !value.selected.isEmpty else { return }
    if rename { value.saved[value.selected]=nil }
    value.selected=name; value.saved[name]=style
  }
  func duplicate() {
    let base=(value.selected.isEmpty ? style.preset.rawValue:value.selected) + " copy"
    var name=base, n=1
    while !available(name) { n+=1; name=base+" \(n)" }
    save(name)
  }
  func delete() { guard !value.selected.isEmpty else { return }; value.saved[value.selected]=nil; value.selected=""; apply(.scarrlett) }
  @ObservationIgnored var committed:((Collection)->Void)?
  func commit() {
    defer {committed?(value)}
    rememberNamedEdit()
    storage.set(try? JSONEncoder().encode(value),forKey:Self.key)
  }
}

// Compute companion text independently of layout and the playback clock.
enum LyricLanguage {
  static let codes=["ar","zh","en","fr","de","hi","id","ja","ko","ms","pt","es","th","tr","vi","ru","uk","it","nl","pl","sv","he","bn","ta","fil","ca","cs","el","ro","da","fi","no","fa","ur"]
  static func normalize(_ tag:String)->String {
    let code=tag.trimmingCharacters(in:.whitespacesAndNewlines).lowercased().prefix { $0 != "-" && $0 != "_" }
    guard (2...3).contains(code.count),code.allSatisfy({ $0.isASCII && $0.isLetter }) else { return "" }
    return String(code)
  }
  static func comparable(_ text:String)->String {
    text.folding(options:[.caseInsensitive,.diacriticInsensitive,.widthInsensitive],locale:Locale(identifier:"en_US_POSIX"))
      .filter { $0.isLetter || $0.isNumber }
  }
  static func script(_ text:String,default fallback:String) -> String {
    var han=false
    for u in text.unicodeScalars {
      switch u.value {
      case 0x0600...0x06ff,0x0750...0x077f: return "ar"
      case 0x3040...0x30ff: return "ja"
      case 0xac00...0xd7a3,0x1100...0x11ff: return "ko"
      case 0x0e00...0x0e7f: return "th"
      case 0x3400...0x9fff: han=true
      default: break
      }
    }
    return han ? (fallback == "ja" ? "ja":"zh"):fallback
  }
  // A generic Han-to-Latin transform pronounces kanji as Mandarin. Ask
  // the Japanese tokenizer for word readings before falling back to kana.
  static func japanese(_ text:String)->String {
    let ns=text as NSString
    let tokenizer=CFStringTokenizerCreate(nil,text as CFString,CFRangeMake(0,ns.length),
      kCFStringTokenizerUnitWordBoundary,Locale(identifier:"ja_JP") as CFLocale)
    var reading="", end=0
    while !CFStringTokenizerAdvanceToNextToken(tokenizer).isEmpty {
      let range=CFStringTokenizerGetCurrentTokenRange(tokenizer)
      guard range.location >= end,range.length > 0 else { break }
      if range.location>end { reading+=ns.substring(with:NSRange(location:end,length:range.location-end)) }
      let raw=ns.substring(with:NSRange(location:range.location,length:range.length))
      let token=CFStringTokenizerCopyCurrentTokenAttribute(tokenizer,kCFStringTokenizerAttributeLatinTranscription) as? String
      let word=token ?? raw
      if reading.last?.isLetter == true && word.first?.isLetter == true { reading+=" " }
      reading+=word
      end=range.location+range.length
    }
    if end<ns.length { reading+=ns.substring(from:end) }
    return reading == text ? "":reading
  }
  static func prepare(_ rows:[Line]) -> [Line] {
    let block=rows.prefix(80).map(\.words).joined(separator:"\n")
    let fallback=NLLanguageRecognizer.dominantLanguage(for:block)?.rawValue.components(separatedBy:"-").first ?? "und"
    return rows.map { row in
      if Task.isCancelled { return row }
      var copy=row
      copy.language=normalize(row.language)
      if copy.language.isEmpty || copy.language=="und" { copy.language=script(row.words,default:fallback) }
      let original=comparable(row.words)
      func companion(_ value:String)->String {
        let key=comparable(value)
        return key.isEmpty || key==original ? "":value.trimmingCharacters(in:.whitespacesAndNewlines)
      }
      copy.translation=companion(row.translation)
      copy.pronunciation=companion(row.pronunciation)
      if copy.pronunciation.isEmpty {
        let result=copy.language == "ja" ? japanese(row.words):row.romanized
        copy.pronunciation=companion(result)
      }
      return copy
    }
  }
}

struct LyricPreferences:Codable,Equatable,Sendable {
  var quick=false,refresh=false,romanOnly=false
  var target="en",fallback=""
  var secondary=100
  var shift=0,words=0,lines=0
  var sources=LyricOrder()
  var translateMissing=false
  func destination(for language:String)->String {
    let code=LyricLanguage.normalize(language)
    return code==target ? (fallback==code ? "":fallback):target
  }
  func delay(wordTimed:Bool)->Double {
    Double(max(-150,min(150,shift))+max(-50,min(50,wordTimed ? words:lines)))/10
  }
}

extension LyricStyle {
  func roman(_ lang:String="")->Bool {["Both","Pronunciation"].contains(reading(for:lang))}
  func translated(_ lang:String="")->Bool {["Both","Translation"].contains(reading(for:lang))}
  mutating func show(roman:Bool,translation:Bool,language:String=""){
    let mode=roman ? (translation ? "Both":"Pronunciation"):(translation ? "Translation":"Original")
    if language.isEmpty {reading=mode}
    else {languages[language]=mode==reading ? nil:mode}
  }
}

extension Line {
  func displayed(only:Bool,style:LyricStyle)->Line {
    guard only,style.roman(language),!pronunciation.isEmpty else{return self}
    var row=self
    row.words=pronunciation
    row.syllables=romanCues ?? []
    row.pronunciation=""
    if LyricLanguage.comparable(row.translation)==LyricLanguage.comparable(row.words){row.translation=""}
    return row
  }
}

// Only use installed language pairs. No lyric text is sent to a web service.
enum CompanionTranslation {
  static func resolve(_ input:[Line],options:LyricPreferences,style:LyricStyle) async -> ([Line],Bool) {
    var rows=input,missing=false
    var groups=[String:[Int]]()
    for i in rows.indices {
      let line=rows[i],lang=line.language
      let target=options.destination(for:lang)
      guard style.translated(lang),!target.isEmpty else {rows[i].translation="";continue}
      if let supplied=line.translations, !supplied.isEmpty {
        rows[i].translation=supplied[target] ?? ""
      } else if !line.translation.isEmpty,
                (NLLanguageRecognizer.dominantLanguage(for:line.translation)?.rawValue.split(separator:"-").first.map(String.init) ?? "en") != target {
        rows[i].translation=""
      }
      if options.translateMissing,rows[i].translation.isEmpty,!line.words.isEmpty,lang != "und" {
        groups[lang,default:[]].append(i)
      }
    }
    for (lang,indices) in groups {
      guard !Task.isCancelled else {break}
      let source=Locale.Language(identifier:lang)
      let target=Locale.Language(identifier:options.destination(for:lang))
      guard await LanguageAvailability().status(from:source,to:target) == .installed else {missing=true;continue}
      let session=TranslationSession(installedSource:source,target:target)
      do {
        for start in stride(from:0,to:indices.count,by:32) {
          try Task.checkCancellation()
          let batch=indices[start..<min(start+32,indices.count)].map {
            TranslationSession.Request(sourceText:rows[$0].words,clientIdentifier:String($0))
          }
          let replies=try await session.translations(from:batch)
          for reply in replies {
            if let key=reply.clientIdentifier,let i=Int(key),rows.indices.contains(i),
               LyricLanguage.comparable(reply.targetText) != LyricLanguage.comparable(rows[i].words) {
              rows[i].translation=reply.targetText
            }
          }
        }
      } catch {missing=true}
    }
    return (rows,missing)
  }
}
