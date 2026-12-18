import SwiftUI
import AVFoundation
@main @MainActor struct Runner {
  static func main() {
    let app=NSApplication.shared
    let parent=Bundle.main.bundleURL.deletingLastPathComponent()
    let log=parent.appending(path:Bundle.main.bundleURL.deletingPathExtension().lastPathComponent+".log")
    FileManager.default.createFile(atPath:log.path,contents:nil)
    if let out=try? FileHandle(forWritingTo:log) {
      dup2(out.fileDescriptor,1);dup2(out.fileDescriptor,2)
    }
    setbuf(__stdoutp,nil)
    FileManager.default.changeCurrentDirectoryPath(parent.deletingLastPathComponent().deletingLastPathComponent().path)
    app.setActivationPolicy(.accessory)
    let window=NSWindow(contentRect:.init(x:0,y:0,width:360,height:94),styleMask:[.titled,.closable],backing:.buffered,defer:false)
    window.title=Bundle.main.bundleURL.deletingPathExtension().lastPathComponent
    window.contentView=NSHostingView(rootView:Session())
    window.center(); window.orderFrontRegardless()
    app.run()
  }
  struct Session: View {
    @State var running=false
    func run() {
      guard !running else { return }
      running=true
      Task { @MainActor in
        do { try await TestCase.main();print("Completed") }
        catch { print("Error",error) }
        fflush(nil);exit(0)
      }
    }
    var body:some View {
      VStack {
        #if TONE
        Text("Scarrlett  •  400 Hz continuity check")
        Button("Play soft test tone",action:run).disabled(running)
        #else
        Text("Scarrlett  •  Muted playback check").onAppear(perform:run)
        #endif
      }.frame(width:360,height:94)
    }
  }
}
