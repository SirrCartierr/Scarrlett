// Run swift Scripts/Icon.swift from the project root. Coordinates are in a 1024 pt design grid.
import AppKit
let root=URL(fileURLWithPath:"Sources/Scarrlett.xcassets/AppIcon.appiconset")
struct Catalog:Decodable {
  struct Slot:Decodable {let size,scale,filename:String}
  let images:[Slot]
}
func color(_ rgb:Int)->NSColor {
  NSColor(srgbRed:CGFloat(rgb>>16)/255,green:CGFloat(rgb>>8&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
}
for slot in try JSONDecoder().decode(Catalog.self,from:Data(contentsOf:root.appending(path:"Contents.json"))).images {
  let pixels=Int(slot.size.split(separator:"x")[0])! * Int(slot.scale.prefix(1))!
  let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
  let ctx=NSGraphicsContext(bitmapImageRep:bitmap)!
  NSGraphicsContext.current=ctx
  let c=ctx.cgContext
  let scale=CGFloat(pixels)/1024
  c.translateBy(x:0,y:CGFloat(pixels))
  c.scaleBy(x:scale,y:-scale)
  let tile=NSBezierPath(roundedRect:NSRect(x:100,y:100,width:824,height:824),xRadius:186,yRadius:186)
  NSGradient(colors:[color(0x302628),color(0x110D0F),color(0x070709)])!.draw(in:tile,angle:74)
  if pixels>32 {
    color(0x4D3C3C).setStroke()
    tile.lineWidth=3
    tile.stroke()
  } else {
    c.translateBy(x:-41,y:-41)
    c.scaleBy(x:1.08,y:1.08)
  }
  let s=NSBezierPath()
  func curve(_ x:CGFloat,_ y:CGFloat,_ a:CGFloat,_ b:CGFloat,_ u:CGFloat,_ v:CGFloat){
    s.curve(to:.init(x:u,y:v),controlPoint1:.init(x:x,y:y),controlPoint2:.init(x:a,y:b))
  }
  s.move(to:.init(x:745,y:267))
  curve(595,178,316,202,307,388)
  curve(297,569,608,530,593,635)
  curve(581,718,389,693,290,581)
  s.line(to:.init(x:265,y:733))
  curve(426,839,718,808,729,613)
  curve(739,433,427,462,444,366)
  curve(457,295,611,310,721,409)
  s.close()
  NSGradient(colors:[color(0xFF603D),color(0xFF2117),color(0xDB0006),color(0x8D0003)])!.draw(in:s,angle:68)
  if pixels>32 {
    s.addClip()
    let fold=NSBezierPath()
    fold.move(to:.init(x:287,y:353))
    fold.curve(to:.init(x:733,y:653),controlPoint1:.init(x:323,y:522),controlPoint2:.init(x:718,y:448))
    fold.line(to:.init(x:810,y:222))
    fold.line(to:.init(x:287,y:164))
    fold.close()
    NSGradient(colors:[color(0xFF4931),color(0xFC1009),color(0x990001)])!.draw(in:fold,angle:100)
    NSColor.white.withAlphaComponent(0.32).setStroke()
    fold.lineWidth=3
    fold.stroke()
    s.lineWidth=4
    s.stroke()
  }
  NSGraphicsContext.current=nil
  try bitmap.representation(using:.png,properties:[:])!.write(to:root.appending(path:slot.filename))
}
