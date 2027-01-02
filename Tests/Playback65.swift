import AVFoundation
@MainActor private final class TransportProbe:FilePlayback {
  var isPlaying=false
  var duration=40.0
  var currentTime=0.0
  var volume:Float=0
  func play()->Bool {isPlaying=true;return true}
  func pause(){isPlaying=false}
  func stop(){isPlaying=false;currentTime=0}
}
import AppKit
@main @MainActor struct Playback65 {
  static func sample(_ rgb:Int,_ stripe:Int?=nil)->DecodedArt {
    let rep=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:48,pixelsHigh:48,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:192,bitsPerPixel:32)!
    let data=rep.bitmapData!
    for i in 0..<2304 {
      let color=(i%48<12 ? stripe:nil) ?? rgb
      for j in 0...2 {data[i*4+j]=UInt8((color>>(16-j*8))&255)}
      data[i*4+3]=255
    }
    return DecodedArt.decode(rep.representation(using:.png,properties:[:])!,limit:960)!
  }
  static func main() {
    _=NSApplication.shared
    let name=UUID().uuidString,d=UserDefaults(suiteName:name)!
    defer {d.removePersistentDomain(forName:name)}
    let p=Player(likes:Likes(d),artwork:{_ in nil})
    p.networkChanged(available:false)
    let blue=sample(0x2878d8,0xe88a27),red=sample(0xe03943)
    let gray=sample(0x484848)
    precondition(blue.accent&255 > blue.accent>>16 && blue.secondary != nil)
    precondition(red.accent>>16 > red.accent&255)
    precondition(gray.accent&255 == gray.accent>>16 && gray.secondary==nil)
    func track(_ i:Int,_ album:String)->LikedTrack {
      LikedTrack(song:SongInfo(title:"Sample \(i)",artist:"Guest \(i)",album:"Record",duration:45),source:"YouTube Music",uri:String(format:"%011d",i),file:nil,albumID:album)
    }
    p.playStream(track(1,"A"));p.acceptCover(blue)
    let original=p.backgroundCover
    p.playStream(track(2,"A"))
    precondition(p.backgroundCover === original && p.artworkTint==blue.accent)
    p.acceptCover(red)
    precondition(p.backgroundCover === original && p.artworkTint==blue.accent && p.secondaryTint==blue.secondary)
    p.playStream(track(3,"B"));p.acceptCover(red)
    precondition(p.artworkTint==red.accent && p.backgroundCover !== original)
    print("PASS cover dominance, secondary, neutral, same-album continuity and album switch")
    p.select("Local");p.info=track(4,"C").song;p.audio=TransportProbe()
    p.sheet=LyricSheet(lines:[Line(time:1,words:"First"),Line(time:8,words:"Second")])
    for _ in 0..<2 {SystemPlayback.dispatch(.play,to:p)}
    precondition(p.playing)
    SystemPlayback.dispatch(.seek(9),to:p)
    precondition(SystemPlayback.lyric(p,enabled:true)=="Second" && SystemPlayback.lyric(p,enabled:false)==nil)
    precondition(SystemPlayback.makeArtwork(nil,line:"Second") != nil)
    for _ in 0..<2 {SystemPlayback.dispatch(.pause,to:p)}
    precondition(!p.playing)
    SystemPlayback.dispatch(.previous,to:p)
    precondition(p.time==0)
    print("PASS play, pause, previous, seek, optional lyric image and privacy default")
  }
}
