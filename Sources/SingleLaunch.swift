import AppKit

enum SingleLaunch {
  // Hold the descriptor until process exit. Kernel locks also clear on crashes.
  static func acquire(_ path:String) throws -> Int32? {
    let fd = Darwin.open(path,O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC,0o600)
    guard fd >= 0 else {throw POSIXError(.EIO)}
    if flock(fd,LOCK_EX | LOCK_NB) == 0 {return fd}
    let busy = errno == EWOULDBLOCK
    close(fd)
    if busy {return nil}
    throw POSIXError(.EIO)
  }
  @MainActor static func claim() {
    guard let id=Bundle.main.bundleIdentifier else{return}
    do {
      let root=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
      if try acquire(root.appendingPathComponent(id+".instance").path) != nil {return}
    } catch {
      // When storage is unavailable, defer to the oldest running copy.
      guard NSRunningApplication.runningApplications(withBundleIdentifier:id).contains(where:{
        ($0.launchDate ?? .distantFuture) < (NSRunningApplication.current.launchDate ?? .distantPast)
      }) else{return}
    }
    if let owner=NSRunningApplication.runningApplications(withBundleIdentifier:id).first(where:{$0.processIdentifier != getpid() && !$0.isTerminated}) {
      owner.unhide()
      owner.activate(options:[.activateAllWindows])
    }
    exit(0)
  }

  // A non-GUI child waits for the old process to exit. Never force a new
  // instance. Launch Services can reuse a copy started manually during exit.
  static func handoff(_ app:URL, parent:pid_t = getpid(), opener:String="/usr/bin/open") throws -> Process {
    let child=Process()
    child.executableURL=URL(fileURLWithPath:"/bin/sh")
    child.arguments=["-c", """
      n=0
      while kill -0 "$1" 2>/dev/null; do
        [ "$n" -lt 300 ] || exit 1
        /bin/sleep 0.1
        n=$((n+1))
      done
      exec "$2" -a "$3"
      ""","Scarrlett-update",String(parent),opener,app.path]
    child.standardInput=FileHandle.nullDevice
    child.standardOutput=FileHandle.nullDevice
    child.standardError=FileHandle.nullDevice
    try child.run()
    return child
  }
}
