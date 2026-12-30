// Run with bash Tests/ui.sh Sources Signal141 signal141 -Onone -D CHECK141
#if !CHECK141
#error("Pass -D CHECK141 to enable signal capture and mute the test output.")
#endif
import SwiftUI
import AVFoundation
import Synchronization

@main struct Signal141 {
  static let spans = Mutex<[String:(Double,Double,Int)]>([:])
  static func capture(_ id:String,_ b:AVAudioPCMBuffer,_ time:AVAudioTime) {
    guard let x=b.floatChannelData?[0], time.isHostTimeValid else {return}
    let n=Int(b.frameLength), rate=b.format.sampleRate
    let samples=UnsafeBufferPointer(start:x,count:n)
    guard let first=samples.firstIndex(where:{abs($0)>0.001}),
          let last=samples.lastIndex(where:{abs($0)>0.001}) else {return}
    let start=AVAudioTime.seconds(forHostTime:time.hostTime)
    spans.withLock { data in
      let old=data[id]
      data[id]=(old?.0 ?? start+Double(first)/rate,start+Double(last+1)/rate,(old?.2 ?? 0)+last-first+1)
    }
  }
  @MainActor static func main() async throws {
    _=NSApplication.shared
    let name=UUID().uuidString,d=UserDefaults(suiteName:name)!
    let dir=URL.temporaryDirectory.appending(path:name)
    try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
    defer { d.removePersistentDomain(forName:name); try? FileManager.default.removeItem(at:dir) }
    d.set(true,forKey:"gapless")
    let p=Player(likes:Likes(d,directory:dir))
    p.online=false
    let files=(0..<3).map { dir.appending(path:"check\($0).wav") }
    let format=AVAudioFormat(standardFormatWithSampleRate:48000,channels:1)!
    let buffer=AVAudioPCMBuffer(pcmFormat:format,frameCapacity:48000)!
    buffer.frameLength=48000
    for (n,url) in files.enumerated() {
      let out=try AVAudioFile(forWriting:url,settings:format.settings)
      for i in 0..<48000 {buffer.floatChannelData![0][i]=Float(sin(Double(i)*Double(400+n*100)*2*Double.pi/48000))*0.1}
      for _ in 0..<32 {try out.write(from:buffer)}
    }
    p.tracks=[files[0],files[1],files[0],files[2]]
    p.select("Local")
    p.seek(1)
    p.shuffle=true
    precondition(p.tracks[0]==files[0] && p.time==1)
    p.shuffle=false
    precondition(p.tracks == [files[0],files[1],files[0],files[2]])
    p.sheet=LyricSheet(lines:[Line(time:0,words:"one"),Line(time:2,words:"two")])
    p.seek(3)
    precondition(p.active==1 && p.displayTime==3)
    p.seek(0.5)
    precondition(p.active==0 && p.displayTime==0.5)
    p.tracks=files
    p.select("Local")
    p.control(.volume(60))
    p.control(.toggle)
    var seen=[Int]()
    let until=Date().addingTimeInterval(105)
    while Date()<until && p.playing {
      p.tick()
      if seen.last != p.index {
        seen.append(p.index)
        print("Deck",p.index,p.time)
      }
      try await Task.sleep(for:.milliseconds(15))
    }
    let result=spans.withLock{$0}
    print("Recorded spans",result)
    precondition(seen == [0,1,2] && !p.playing)
    var end:Double?
    for file in files {
      let span=result[file.lastPathComponent]!
      print("Signal seconds",Double(span.2)/48000,"boundary ms",(span.0-(end ?? span.0))*1000)
      precondition(span.2>1530000)
      if let end {precondition(abs(span.0-end)<0.005)}
      end=span.1
    }
    print("PASS three local decks, automatic advance and duplicate shuffle restore")
  }
}
