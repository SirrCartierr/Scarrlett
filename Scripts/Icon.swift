// Run swift Scripts/Icon.swift from the project root. Coordinates are in a 1024 pt design grid.
import AppKit
let root=URL(fileURLWithPath:"Sources/Scarrlett.xcassets/ScarrlettMonogram.appiconset")
struct Catalog:Decodable {
  struct Slot:Decodable {let size,scale,filename:String}
  let images:[Slot]
}
let monogram=NSImage(contentsOfFile:"Scripts/Monogram.png")!.cgImage(forProposedRect:nil,context:nil,hints:nil)!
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
  tile.addClip()
  c.interpolationQuality = .high
  c.translateBy(x:0,y:1024)
  c.scaleBy(x:1,y:-1)
  c.draw(monogram,in:CGRect(x:100,y:100,width:824,height:824))
  NSColor.white.withAlphaComponent(0.12).setStroke()
  tile.lineWidth=4
  tile.stroke()
  NSGraphicsContext.current=nil
  try bitmap.representation(using:.png,properties:[:])!.write(to:root.appending(path:slot.filename))
}
