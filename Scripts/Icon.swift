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
  // Continuous corners and a narrow polished edge, with no exterior shadow.
  let tile=NSBezierPath()
  tile.move(to:.init(x:512,y:100))
  for i in 0..<4 {
    let r=CGFloat(i)*CGFloat.pi/2
    func point(_ x:CGFloat,_ y:CGFloat)->CGPoint {
      CGPoint(x:512+(x-512)*cos(r)-(y-512)*sin(r),y:512+(x-512)*sin(r)+(y-512)*cos(r))
    }
    tile.line(to:point(652,100))
    tile.curve(to:point(924,372),controlPoint1:point(864,100),controlPoint2:point(924,160))
    tile.line(to:point(924,512))
  }
  tile.close()
  NSGradient(colors:[color(0xFFFFFF),color(0xF5F7FA),color(0xDEE4EC),color(0xC3CBD7)])!.draw(in:tile,angle:78)
  tile.addClip()
  if pixels>=64 {
    NSColor.white.withAlphaComponent(0.74).setStroke()
    tile.lineWidth=14
    tile.stroke()
  }
  // Seven overlapping petals form a clockwise rosette. The inner tips leave
  // a small opening so the silhouette stays legible at Finder list sizes.
  let petal=NSBezierPath()
  petal.move(to:.init(x:-13,y:-42))
  petal.curve(to:.init(x:-45,y:-306),controlPoint1:.init(x:-93,y:-89),controlPoint2:.init(x:-144,y:-251))
  petal.curve(to:.init(x:99,y:-207),controlPoint1:.init(x:31,y:-349),controlPoint2:.init(x:106,y:-293))
  petal.curve(to:.init(x:-13,y:-42),controlPoint1:.init(x:95,y:-137),controlPoint2:.init(x:34,y:-78))
  petal.close()
  c.translateBy(x:512,y:512)
  if pixels<=32 { c.scaleBy(x:1.06,y:1.06) }
  let angle=2*CGFloat.pi/7
  let silk=NSGradient(colors:[color(0xFF5232),color(0xFB180D),color(0xBB0009),color(0x760412)])!
  for layer in 0...1 {
    for i in 0..<7 {
      c.saveGState()
      c.rotate(by:angle*CGFloat(i)+0.13)
      if layer==0 {
        c.setShadow(offset:CGSize(width:0,height: -12*scale),blur:22*scale,color:color(0x730207).withAlphaComponent(0.3).cgColor)
        color(0xBF0C08).setFill()
        petal.fill()
      } else {
        // Clip the final petal under the first one at the closing seam.
        if i==6 {
          let mask=NSBezierPath(rect:CGRect(x:-400,y:-400,width:800,height:800))
          let turn=AffineTransform(rotationByRadians:angle)
          let first=petal.copy() as! NSBezierPath
          first.transform(using:turn)
          mask.append(first)
          mask.windingRule = .evenOdd
          mask.addClip()
        }
        silk.draw(in:petal,angle:56)
        petal.addClip()
        if pixels>32 {
          let fold=NSBezierPath()
          fold.move(to:.init(x:-19,y:-35))
          fold.curve(to:.init(x:52,y:-311),controlPoint1:.init(x:31,y:-165),controlPoint2:.init(x:-66,y:-231))
          fold.line(to:.init(x:-170,y:-360))
          fold.line(to:.init(x:-170,y:0))
          fold.close()
          NSGradient(colors:[NSColor.white.withAlphaComponent(0.37),NSColor.white.withAlphaComponent(0)])!.draw(in:fold,angle:85)
          NSColor.white.withAlphaComponent(0.33).setStroke()
          petal.lineWidth=5
          petal.stroke()
        }
      }
      c.restoreGState()
    }
  }
  let heart=NSBezierPath(ovalIn:NSRect(x:-56,y:-56,width:112,height:112))
  NSGradient(colors:[color(0xFFFFF4),color(0xFFE3A5),color(0xF99822)])!.draw(in:heart,angle:64)
  NSGraphicsContext.current=nil
  try bitmap.representation(using:.png,properties:[:])!.write(to:root.appending(path:slot.filename))
}
