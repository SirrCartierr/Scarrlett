import Foundation

@main struct LaunchTest {
  static func main() throws {
    let root=FileManager.default.temporaryDirectory.appendingPathComponent("Scarrlett test "+UUID().uuidString)
    try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
    defer {try? FileManager.default.removeItem(at:root)}
    let lock=root.appendingPathComponent("lock").path
    let first=try SingleLaunch.acquire(lock)!
    for _ in 0..<20 {
      let second=try SingleLaunch.acquire(lock)
      precondition(second == nil)
    }
    close(first)
    let next=try SingleLaunch.acquire(lock)!
    let opener=root.appendingPathComponent("open test")
    try "#!/bin/sh\nprintf '%s\\n' \"$@\" >> \"$0.calls\"\n".write(to:opener,atomically:true,encoding:.utf8)
    try FileManager.default.setAttributes([.posixPermissions:0o700],ofItemAtPath:opener.path)
    let parent=Process()
    parent.executableURL=URL(fileURLWithPath:"/bin/sleep")
    parent.arguments=["1"]
    try parent.run()
    let helper=try SingleLaunch.handoff(root,parent:parent.processIdentifier,opener:opener.path)
    let calls=opener.appendingPathExtension("calls")
    Thread.sleep(forTimeInterval:0.3)
    precondition(!FileManager.default.fileExists(atPath:calls.path))
    let manual=try SingleLaunch.acquire(lock)
    precondition(manual == nil)
    parent.waitUntilExit()
    close(next)
    helper.waitUntilExit()
    let output=try String(contentsOf:calls,encoding:.utf8)
    precondition(helper.terminationStatus==0 && output=="-a\n"+root.path+"\n")
    print("PASS duplicate launches, lock release, manual click during exit and one delayed reopen")
  }
}
