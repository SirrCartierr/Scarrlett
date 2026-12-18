import SwiftUI
import ImageIO
import UniformTypeIdentifiers
// Render a complete, seamless cycle from the app's own native mesh.
@main @MainActor struct Waves {
  static func main() throws {
    _=NSApplication.shared
    let fps=12
    let count=54*fps
    let out=URL(fileURLWithPath:"../Scarrlett-1.0-waves.gif")
    let destination=CGImageDestinationCreateWithURL(out as CFURL,UTType.gif.identifier as CFString,count,nil)!
    CGImageDestinationSetProperties(destination,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
    let view=NSHostingView(rootView:CrimsonSilk.frame(at:0))
    view.frame=NSRect(x:0,y:0,width:600,height:348)
    let window=NSWindow(contentRect:view.bounds,styleMask:[.borderless],backing:.buffered,defer:false)
    window.contentView=view
    for i in 0..<count {
      try autoreleasepool {
        view.rootView=CrimsonSilk.frame(at:Double(i)/Double(fps))
        view.layoutSubtreeIfNeeded()
        let bitmap=view.bitmapImageRepForCachingDisplay(in:view.bounds)!
        view.cacheDisplay(in:view.bounds,to:bitmap)
        if i%108==0 {
          print("frame",i)
          try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/v1/wave-\(i).png"))
        }
        let delay = i%3==0 ? 0.09:0.08
        CGImageDestinationAddImage(destination,bitmap.cgImage!,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:delay]] as CFDictionary)
      }
    }
    precondition(CGImageDestinationFinalize(destination))
    let source=CGImageSourceCreateWithURL(out as CFURL,nil)!
    precondition(CGImageSourceGetCount(source)==count)
    print("Verified",count,"frames")
  }
}
