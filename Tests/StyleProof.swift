import SwiftUI
import CryptoKit

@main @MainActor struct StyleProof {
  static func main() throws {
    _=NSApplication.shared
    let file=URL(fileURLWithPath:".build/v1/saved-style.json")
    let domain="ScarrlettTest."+UUID().uuidString
    let defaults=UserDefaults(suiteName:domain)!
    defer { defaults.removePersistentDomain(forName:domain) }
    let key="lyrics.styles.v1"
    if CommandLine.arguments.contains("reload") {
      defaults.set(try Data(contentsOf:file),forKey:key)
      let b=StyleBook(defaults)
      precondition(b.value.selected=="Midnight" && b.style.tones[1].rgb==0xff648c && b.style.languages["ja"]=="Pronunciation" && b.style.travel==1.05)
      precondition(b.style.face=="Rounded" && b.style.reading=="Original")
      let all=try JSONDecoder().decode([LyricStyle].self,from:Data(contentsOf:file.deletingLastPathComponent().appending(path:"variants.json")))
      for variant in all {
        defaults.set(try JSONEncoder().encode(StyleBook.Collection(style:variant)),forKey:key)
        precondition(StyleBook(defaults).style == variant)
      }
      print("Fresh process reopened Midnight and",all.count,"style variants from isolated v1 data")
      return
    }
    let b=StyleBook(defaults)
    precondition(b.style.follow=="Glide" && b.style.placement=="Centre")
    for mode in ["Manual","Glide","Line"] {
      let stored=StyleBook(defaults)
      stored.apply(.velvet)
      stored.style.follow=mode
      stored.commit()
      let reopened=StyleBook(defaults)
      precondition(reopened.style==stored.style && reopened.style.follow==mode && reopened.style.placement=="Centre")
    }
    defaults.removeObject(forKey:key)
    print("Checked automatic defaults and saved Manual, Glide and Line settings")
    for size in [CGSize(width:750,height:520), CGSize(width:1060,height:686), CGSize(width:1520,height:944)] {
      for top in [nil, size.height - 110] as [CGFloat?] {
        for expanded in [false,true] {
          let layout=StylePanelLayout(size:size,barTop:top,expanded:expanded)
          let panel=layout.panel, regions=layout.outside
          precondition(abs(panel.midX - size.width/2) < 1 && panel.minY>=14)
          precondition(panel.maxY <= (top ?? size.height)-14 && panel.height>=370)
          precondition(regions.allSatisfy { !$0.intersects(panel) })
          let area=regions.reduce(panel.width*panel.height){ $0 + $1.width*$1.height }
          precondition(area == size.width*size.height)
        }
      }
    }
    let draft=StyleEdit(b)
    draft.naming="Save As"
    b.apply(.pulse)
    precondition(draft.cancelNaming() && draft.naming.isEmpty && b.style.preset == .pulse)
    precondition(!draft.cancelNaming())
    draft.finish(save:false)
    draft.finish(save:true)
    precondition(b.style.preset == .scarrlett && defaults.data(forKey:key) == nil)
    print("Checked editor insets, outside regions and two-stage Escape")
    let edit=StyleEdit(b)
    b.apply(.velvet)
    b.style.setColour(0xff648c,slot:1,accent:0,theme:0)
    b.style.reading="Original";b.style.languages=["ja":"Pronunciation"];b.style.travel=1.05
    b.save(" Midnight ");edit.finish(save:true)
    let opening=b.value
    let swatchEdit=StyleEdit(b)
    for i in 1...16 { b.saveSwatch(i) }
    b.saveSwatch(9);b.saveSwatch(9);b.saveSwatch(-1)
    precondition(b.value.swatches.first==9 && b.value.swatches.count==12 && Set(b.value.swatches).count==12)
    swatchEdit.finish(save:false)
    precondition(b.value==opening)
    let cancel=StyleEdit(b)
    b.duplicate();b.value.swatches=[];b.style.dim=1;b.delete()
    cancel.finish(save:false);cancel.finish(save:true)
    precondition(b.value==opening && StyleBook(defaults).value==opening)
    precondition(!b.available("  ") && !b.available("MiDNight") && !b.available("Ink"))
    let bytes=defaults.data(forKey:key)!
    try bytes.write(to:file)
    var root=try JSONSerialization.jsonObject(with:bytes) as! [String:Any]
    var saved=root["saved"] as! [String:Any]
    saved["Bad"]=["tones":[]];root["saved"]=saved
    defaults.set(try JSONSerialization.data(withJSONObject:root),forKey:key)
    precondition(StyleBook(defaults).value==opening)
    precondition(LyricStyle.hex(" #fF648c ")==0xff648c && LyricStyle.hex("7cd9FF")==0x7cd9ff)
    for bad in ["","--0000","12ZFFF","##123456","#12345","0000000","ff2 33"] { precondition(LyricStyle.hex(bad)==nil) }
    b.style.resetVisuals(.pulse)
    precondition(b.style.reading=="Original" && b.style.languages["ja"]=="Pronunciation")
    b.style.source="Album"
    precondition(b.style.colours(accent:123,theme:678,contrast:false)[1].rgb==123)
    b.style.source="Follow app"
    precondition(b.style.colours(accent:123,theme:678,contrast:false)[1].rgb==678)
    b.style.setColour(199,slot:1,accent:123,theme:678)
    precondition(b.style.source=="Fixed" && b.style.colours(accent:999,theme:234,contrast:false)[1].rgb==199)
    for preset in LyricStyle.Preset.allCases {
      for slot in 0...4 {
        var style=LyricStyle.make(preset)
        style.setPalette("Follow app",accent:123,theme:678)
        let resolved=style.colours(accent:123,theme:678,contrast:false)
        var pinned=style
        pinned.setPalette("Fixed",accent:123,theme:678)
        precondition(pinned.colours(accent:999,theme:444,contrast:true)==resolved)
        style.setColour(222,slot:slot,accent:123,theme:678)
        var expected=resolved
        expected[slot].rgb=222
        precondition(style.tones==expected && style.source=="Fixed")
      }
    }
    let partial:[String:Any]=["preset":"Velvet","size":1.2,"blur":-1,"follow":"Broken",
      "languages":[" JA_JP ":"Translation","zh-Hant":"Pronunciation","de":"Broken"]]
    let broken:[String:Any]=["style":partial,"saved":["Good":partial,"Bad":["tones":[]]],"swatches":[0,0,-1,0x1000000]]
    defaults.set(try JSONSerialization.data(withJSONObject:broken),forKey:key)
    let healed=StyleBook(defaults)
    precondition(healed.style.face=="Rounded" && healed.style.size==1.2 && healed.style.blur==0.55 && healed.style.follow=="Glide")
    precondition(healed.style.languages==["ja":"Translation","zh":"Pronunciation"] && healed.value.swatches==[0])
    precondition(healed.value.saved.count==1 && healed.value.saved["Good"]==healed.style)
    var normal=LyricStyle.make(.afterglow)
    let savedEffects=normal
    precondition(!normal.effectsAllowed(reduce:true,economical:false) && !normal.effectsAllowed(reduce:false,economical:true))
    normal.instant=true
    precondition(!normal.effectsAllowed(reduce:false,economical:false))
    normal.instant=false
    precondition(normal.effectsAllowed(reduce:false,economical:false) && normal==savedEffects)
    let xml=#"<tt xml:lang="JA_jp"><body><p begin="1s">星がほどける</p><p xml:lang="ar-EG" begin="3s">مساء النور</p></body></tt>"#
    let parsed=LyricLanguage.prepare(Line.read(xml))
    precondition(parsed.map(\.language)==["ja","ar"])
    let filtered=LyricLanguage.prepare([Line(time:1,words:"Rain",translation:"RAIN!",pronunciation:"  ...  ",language:"en-GB")])[0]
    precondition(filtered.translation.isEmpty && filtered.pronunciation.isEmpty)
    let layoutID=UUID()
    let key1=LyricTypes(layoutID,width:350,style:normal)
    normal.tones[0].opacity=0.2;normal.glow=0;normal.dim=0;normal.romanAlpha=0.5
    precondition(key1==LyricTypes(layoutID,width:350,style:normal))
    for key in [\LyricStyle.spacing,\.size,\.width,\.romanSize,\.translationSize] {
      var next=normal;next[keyPath:key]+=0.02
      precondition(key1 != LyricTypes(layoutID,width:350,style:next))
    }
    print("Passed 30 palette pins, effect suppression, cache, normalized TTML, damaged v1, rollback and hex checks")
    let p=Player()
    p.info=PreviewSong.info
    var original=VersePreview.example
    original[2].words+=" 明日の空に広がる雲を見上げています"
    original[2].pronunciation="Hoshi ga hodokeru"
    p.sheet = .init(lines:original)
    p.time=8.45
    let base=LyricStyle.make(.scarrlett)
    p.styles.style=base
    UserDefaults.standard.set(false,forKey:"motion")
    let pair=HStack(spacing:0) {
      Karaoke(p:p,look:.original).frame(width:416,height:380).background(Aura(p:p,look:.original,nowPlaying:true))
      VersePreview(p:p,demo:false).frame(width:416)
    }.frame(width:832,height:380).background(.black).environment(\.colorScheme,.dark)
    let host=NSHostingView(rootView:pair)
    host.frame=NSRect(x:0,y:0,width:832,height:380)
    let window=NSWindow(contentRect:host.bounds,styleMask:[.borderless],backing:.buffered,defer:false)
    window.contentView=host
    @MainActor func image(_ s:LyricStyle)->[String] {
      p.styles.style=s
      host.layoutSubtreeIfNeeded()
      RunLoop.main.run(until:Date().addingTimeInterval(0.14))
      host.layoutSubtreeIfNeeded()
      let rep=host.bitmapImageRepForCachingDisplay(in:host.bounds)!
      host.cacheDisplay(in:host.bounds,to:rep)
      return [0,416].map { x in
        let part=rep.cgImage!.cropping(to:CGRect(x:x,y:0,width:416,height:380))!
        return SHA256.hash(data:part.dataProvider!.data! as Data).prefix(8).map{String(format:"%02x",$0)}.joined()
      }
    }
    let fields:[(String,WritableKeyPath<LyricStyle,Double>,Double,Double)]=[
      ("travel",\.travel,0.1,1.4),("bounce",\.bounce,0,0.4),("fade",\.fade,0,1),("idle",\.idle,1,15),
      ("lift",\.lift,0,3),("scale",\.scale,0,0.12),("glow",\.glow,0,1),("dim",\.dim,0,1),
      ("size",\.size,0.65,1.75),("width",\.width,0.60,1),("spacing",\.spacing,0,18),
      ("gap",\.gap,0.18,1.1),("edge",\.edge,0,0.32),("blur",\.blur,0,2.5),
      ("pronunciation size",\.romanSize,0.4,0.95),("translation size",\.translationSize,0.4,0.95),
      ("pronunciation contrast",\.romanAlpha,0.2,1),("translation contrast",\.translationAlpha,0.2,1)
    ]
    var variants=[LyricStyle](), timings=[Double]()
    _=image(base)
    @MainActor func exercise(_ label:String,_ options:[LyricStyle]) {
      var hashes=[[String]]()
      for s in options {
        let snapshot=b.value, rollback=StyleEdit(b)
        b.style=s;rollback.finish(save:false);precondition(b.value==snapshot)
        let done=StyleEdit(b);b.style=s;done.finish(save:true)
        precondition(StyleBook(defaults).style==s)
        variants.append(s)
        hashes.append(autoreleasepool { image(s) })
      }
      let counts=[0,1].map { i in Set(hashes.map{$0[i]}).count }
      print(label,options.count,"app",counts[0],"preview",counts[1])
      if label.hasPrefix("timed rgb") || label.hasPrefix("opacity") || ["presets","reading","highlight","size","width","weight","font","palette","gradient","dim","place"].contains(label) {
        precondition(counts.allSatisfy { $0==options.count },"No visible change in "+label)
      }
    }
    for (label,path,lo,hi) in fields {
      exercise(label,[lo,(lo+hi)/2,hi].map { v in var s=base;s[keyPath:path]=v;return s })
    }
    for i in 0...4 {
      exercise("opacity \(i)",[0.15,0.58,1.0].map { v in
        var s=base;s.tones[i].opacity=v;if i==0 { s.highlight="Line" };return s
      })
    }
    let choices:[(String,WritableKeyPath<LyricStyle,String>,[String])]=[
      ("follow",\.follow,["Glide","Line","Manual"]),("place",\.placement,["Top","Centre","Lower"]),
      ("easing",\.easing,["Spring","Soft","Precise"]),("highlight",\.highlight,["Timed","Line","Quiet"]),
      ("font",\.face,["System","Rounded","Serif","Mono"]),("weight",\.weight,["Regular","Medium","Semibold","Bold","Heavy"]),
      ("align",\.alignment,["Natural","Left","Centre","Right"]),("reading",\.reading,LyricStyle.readings),
      ("palette",\.source,["Album","Fixed","Follow app"])]
    for (label,path,options) in choices {
      exercise(label,options.map{ var s=base;s[keyPath:path]=$0;return s })
    }
    for slot in 0..<5 {
      exercise("timed rgb \(slot)",[0xff3155,0x42ff99,0x99aaff].map { color in
        var variant=base
        variant.setColour(color,slot:slot,accent:p.accent,theme:Look.original.lyricTint)
        return variant
      })
    }
    var g=base;g.gradient=true
    var fast=base;fast.instant=true
    exercise("gradient",[base,g])
    exercise("instant",[base,fast])
    exercise("presets",LyricStyle.Preset.allCases.map(LyricStyle.make))
    var custom=base
    custom.source="Fixed"; custom.tones=[.init(0x88ffff),.init(0xff3344),.init(0xdfdc20),.init(0x44ee51),.init(0x768fff)]
    precondition(custom.role(distance:-1)==3 && custom.role(distance:1)==2 && custom.role(distance:0)==0)
    exercise("distinct roles",[base,custom])
    for i in 0..<100 {
      let start=ProcessInfo.processInfo.systemUptime
      p.styles.style.tones[1].opacity=0.15+0.85*Double(i)/99
      host.layoutSubtreeIfNeeded();CATransaction.flush()
      timings.append(1000*(ProcessInfo.processInfo.systemUptime-start))
    }
    timings.sort()
    print("100 paint operations incl layout+flush ms",timings[50],timings[95],timings[99])
    try JSONEncoder().encode(variants).write(to:file.deletingLastPathComponent().appending(path:"variants.json"))
    print("verified variants",variants.count)
    p.styles.style=base
    let clean=VersePreview.example
    for kind in ["line","plain","language"] {
      var sheet=clean
      for i in sheet.indices { sheet[i].syllables=[] }
      sheet[2].language="JA_jp"
      p.sheet = kind=="plain" ? .init(plain:"A quiet room\nA long evening\nA star above"):.init(lines:sheet)
      _=image(base)
      let start=image(base)
      var changed=base
      if kind=="language" { changed.languages["ja"]="Original" }
      else { changed.setColour(0x21edaf,slot:0,accent:p.accent,theme:0) }
      let end=image(changed)
      print(kind,"main changed",start[0] != end[0],"preview changed",start[1] != end[1])
      precondition(start[0] != end[0] && start[1] != end[1])
    }
  }
}
