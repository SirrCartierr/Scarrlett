import SwiftUI
#if canImport(Sparkle)
import Sparkle
#endif

// Only the Scarrlett Mac release formats are eligible. A final version sorts
// after every preview of that version, even if the preview has a large number.
struct ReleaseNumber: Comparable {
  let version: String
  let parts: [Int]
  let beta: Int?
  var suffix: String { version + (beta.map { "-beta.\($0)" } ?? "") }

  init?(_ suffix: String) {
    guard let match = suffix.wholeMatch(of: /([0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5})(?:-beta\.([1-9][0-9]{0,4}))?/) else { return nil }
    version = String(match.1)
    parts = version.split(separator: ".").compactMap { Int($0) }
    guard parts.map(String.init).joined(separator: ".") == version else { return nil }
    beta = match.2.flatMap { Int($0) }
  }

  static func < (lhs: Self, rhs: Self) -> Bool {
    if lhs.parts != rhs.parts { return lhs.parts.lexicographicallyPrecedes(rhs.parts) }
    return (lhs.beta ?? Int.max) < (rhs.beta ?? Int.max)
  }

  func eligible(after installed: Self) -> Bool {
    (beta == nil || installed.beta != nil) && self > installed
  }
}

struct PublishedVersion: Decodable {
  let tag_name: String
  let prerelease: Bool
  let draft: Bool
  let assets: [Asset]
  struct Asset: Decodable { let name: String }

  static func newest(_ releases: [Self], after local: String) -> String? {
    guard let installed = ReleaseNumber(local) else { return nil }
    return releases.compactMap { release -> ReleaseNumber? in
      guard !release.draft, release.tag_name.hasPrefix("v"),
            let number = ReleaseNumber(String(release.tag_name.dropFirst())),
            release.prerelease == (number.beta != nil), number.eligible(after: installed),
            release.assets.contains(where: { $0.name == "Scarrlett-" + number.version + ".zip" })
      else { return nil }
      return number
    }.max()?.suffix
  }
}

@MainActor @Observable final class Updates {
  static let shared=Updates()
  static let releases="https://github.com/SirrCartierr/Scarrlett/releases"
  let previewNumber = Bundle.main.infoDictionary?["ScarrlettPreviewNumber"] as? Int
  var preview: Bool { previewNumber != nil }
  var installed: String { version + (previewNumber.map { "-beta.\($0)" } ?? "") }
  let version=Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.3.6"
  let build=Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "34"
  var panel=false
  var checking=false
  var message=""
  var newer:String?
  var last=UserDefaults.standard.object(forKey:"updates.last") as? Date
  var offered=UserDefaults.standard.string(forKey:"updates.offered")
  var later=UserDefaults.standard.object(forKey:"updates.defer") as? Date
  var automatic=UserDefaults.standard.object(forKey:"updates.auto") as? Bool ?? true {
    didSet {
      UserDefaults.standard.set(automatic,forKey:"updates.auto")
      #if canImport(Sparkle)
      signed?.updater.automaticallyChecksForUpdates=automatic
      #endif
      if !automatic {newer=nil}
      else {check(manual:false)}
    }
  }
  var unattended=false {
    didSet {
      #if canImport(Sparkle)
      signed?.updater.automaticallyDownloadsUpdates=unattended
      #endif
    }
  }
  var installing=false
  var installError=""
  private var key:String? { Bundle.main.infoDictionary?["SUPublicEDKey"] as? String }
  private(set) var direct=false
  func install(_ version:String) {
    guard direct,!checking,!installing,let key,let number=Int(build),
          let target=ReleaseNumber(version),let local=ReleaseNumber(installed),target.eligible(after:local) else{return}
    installing=true
    installError=""
    Task {
      defer { installing=false }
      let current=Bundle.main.bundleURL
      let folder=current.deletingLastPathComponent().appendingPathComponent(".Scarrlett-"+UUID().uuidString)
      do {
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        var cleanup=true
        defer { if cleanup { try? FileManager.default.removeItem(at:folder) } }
        let app=try await DirectUpdate.stage(version:version,installed:number,publicKey:key,directory:folder)
        let plist=try Data(contentsOf:current.appendingPathComponent("Contents/Info.plist"))
        guard let info=try PropertyListSerialization.propertyList(from:plist,format:nil) as? [String:Any],
              info["CFBundleVersion"] as? String==build,
              info["CFBundleIdentifier"] as? String==Bundle.main.bundleIdentifier,
              info["SUPublicEDKey"] as? String==key else {throw DirectUpdate.Failure.invalid}
        try DirectUpdate.swap(current,app)
        cleanup=false
        do {
          let config=NSWorkspace.OpenConfiguration()
          config.createsNewApplicationInstance=true
          _ = try await NSWorkspace.shared.openApplication(at:current,configuration:config)
        } catch {
          try DirectUpdate.swap(current,app)
          cleanup=true
          throw error
        }
        cleanup=true
        NSApp.terminate(nil)
      } catch {
        installError="Update failed. Check the installation location and try again."
      }
    }
  }
  var enabled:Bool {
    #if canImport(Sparkle)
    signed != nil
    #else
    false
    #endif
  }
  #if canImport(Sparkle)
  @ObservationIgnored private var signed:SPUStandardUpdaterController?
  @ObservationIgnored private let delegate=UpdateDelegate()
  #endif
  @ObservationIgnored private var timer:Task<Void,Never>?
  func start(_ accounts:Accounts) {
    guard timer==nil, !enabled else{return}
    // Keep Sparkle for protected locations and existing unattended installs.
    let location=Bundle.main.bundleURL
    var ownCode:SecStaticCode?
    var details:CFDictionary?
    let adhoc = SecStaticCodeCreateWithPath(location as CFURL,[],&ownCode)==errSecSuccess
      && ownCode.map { SecCodeCopySigningInformation($0,SecCSFlags(rawValue:kSecCSSigningInformation),&details)==errSecSuccess } == true
      && ((details as? [String:Any])?[kSecCodeInfoFlags as String] as? UInt32).map { $0 & 0x0002 != 0 } == true  // kSecCodeSignatureAdhoc
    direct = adhoc && !preview && key != nil && location.lastPathComponent=="Scarrlett.app"
      && !UserDefaults.standard.bool(forKey:"SUAutomaticallyUpdate")
      && FileManager.default.isWritableFile(atPath:location.deletingLastPathComponent().path)
      && !location.path.contains("/AppTranslocation/")
    #if canImport(Sparkle)
    if !direct,let key=Bundle.main.infoDictionary?["SUPublicEDKey"] as? String,!key.isEmpty,
       let url=Bundle.main.infoDictionary?["SUFeedURL"] as? String,url.hasPrefix("https://") {
      delegate.accounts=accounts;delegate.manager=self
      let controller=SPUStandardUpdaterController(startingUpdater:false,updaterDelegate:nil,userDriverDelegate:delegate)
      signed=controller
      // Respect the previous GitHub reminder preference on the first Sparkle launch.
      if UserDefaults.standard.object(forKey:"SUEnableAutomaticChecks") == nil {
        UserDefaults.standard.set(automatic,forKey:"SUEnableAutomaticChecks")
      }
      controller.startUpdater()
      automatic=controller.updater.automaticallyChecksForUpdates
      unattended=controller.updater.automaticallyDownloadsUpdates
      return
    }
    #endif
    timer=Task { [weak self] in
      while !Task.isCancelled {
        self?.check(manual:false)
        try? await Task.sleep(for:.seconds(3600))
      }
    }
  }
  func deferNotice() {
    later=Date().addingTimeInterval(86400)
    UserDefaults.standard.set(later,forKey:"updates.defer")
    UserDefaults.standard.set(newer,forKey:"updates.deferredVersion")
    newer=nil;panel=false
  }
  func check(manual:Bool) {
    if manual {panel=true}
    #if canImport(Sparkle)
    if let signed {
      if manual {panel=false;signed.checkForUpdates(nil)}
      return
    }
    #endif
    guard !installing,!checking,manual || automatic else{return}
    if !manual,let last,Date().timeIntervalSince(last)<86400 {
      if let offered, let number = ReleaseNumber(offered), let current = ReleaseNumber(installed),
         number.eligible(after: current), (later ?? .distantPast) <= Date() { newer = offered }
      return
    }
    checking=true
    Task {
      defer {checking=false}
      do {
        let feed = "https://api.github.com/repos/SirrCartierr/Scarrlett/releases"
        let endpoint = URL(string: feed + (preview ? "?per_page=30" : "/latest"))!
        var request=URLRequest(url:endpoint,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:18)
        request.setValue("Scarrlett/"+version,forHTTPHeaderField:"User-Agent")
        let (data,response)=try await URLSession.shared.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode==200 else{throw StoreFailure.offline}
        let decoder = JSONDecoder()
        let releases = try preview ? decoder.decode([PublishedVersion].self, from: data)
                                   : [decoder.decode(PublishedVersion.self, from: data)]
        guard automatic || manual else{return}
        offered = PublishedVersion.newest(releases, after: installed)
        last=Date()
        UserDefaults.standard.set(last,forKey:"updates.last")
        UserDefaults.standard.set(offered,forKey:"updates.offered")
        if offered != UserDefaults.standard.string(forKey:"updates.deferredVersion") {
          later=nil;UserDefaults.standard.removeObject(forKey:"updates.defer")
        }
        if manual || (later ?? .distantPast)<=Date() {newer=offered}
        message=offered==nil ? "No newer Mac release found.":""
      } catch {message="Couldn’t check for updates. Try again when you’re online."}
    }
  }
}
#if canImport(Sparkle)
@MainActor final class UpdateDelegate:NSObject,@MainActor SPUStandardUserDriverDelegate {
  weak var accounts:Accounts?
  weak var manager:Updates?
  var supportsGentleScheduledUpdateReminders:Bool {true}
  func standardUserDriverShouldHandleShowingScheduledUpdate(_ update:SUAppcastItem,andInImmediateFocus focus:Bool)->Bool {
    if accounts?.player.playing==true {manager?.newer=update.displayVersionString;return false}
    return true
  }
  func standardUserDriverWillFinishUpdateSession(){manager?.newer=nil}
}
#endif

struct UpdatePanel:View {
  @Bindable var model:Updates
  var embedded=false
  var body:some View {
    VStack(alignment:.leading,spacing:15) {
      HStack(spacing:14){
        Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:62,height:62)
        VStack(alignment:.leading){
          Text("Scarrlett").font(.title.bold())
          Text("Version \(model.installed) · Build \(model.build)").foregroundStyle(.secondary)
        }
        Spacer()
        if model.checking {ProgressView().controlSize(.small)}
      }
      if let latest=model.newer {
        Text("Scarrlett \(latest) is available").font(.headline)
        if model.direct {
          Button(model.installing ? "Verifying update…" : "Install and Relaunch") {model.install(latest)}
            .disabled(model.installing || model.checking)
          if !model.installError.isEmpty {Text(model.installError)}
          Button("Remind Me Tomorrow"){model.deferNotice()}.disabled(model.installing)
        } else if model.enabled {Button("Review Update…"){model.check(manual:true)}}
        else {
          Link("View release and download",destination:URL(string:Updates.releases+"/tag/v"+latest)!)
          Button("Remind Me Tomorrow"){model.deferNotice()}
        }
      } else if !model.message.isEmpty {Text(model.message)}
      Toggle("Check for updates automatically",isOn:$model.automatic)
      if model.enabled {Toggle("Download and install on quit",isOn:$model.unattended).disabled(!model.automatic)}
      else if model.direct { Text("Updates are verified before installation. Relaunching stops playback.").font(.callout) }
      else {Text(model.preview ? "Checks GitHub daily for previews and stable releases. Install updates manually." : "Checks GitHub daily for stable releases. Install updates manually.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
      if let last=model.last,!model.enabled {Text("Last checked "+last.formatted()).font(.caption).foregroundStyle(.secondary)}
      HStack {
        Button("Check for Updates…"){model.check(manual:true)}.disabled(model.checking)
        Spacer()
        if !embedded {Button("Done"){model.panel=false}.keyboardShortcut(.cancelAction)}
      }.buttonStyle(CollectionButton())
    }.buttonStyle(CollectionButton()).padding(embedded ? 0:22).frame(width:embedded ? nil:410)
      .padding(embedded ? 0:14).preferredColorScheme(.dark)
  }
}

import CryptoKit
import Security

// Use the existing release key. The GitHub listing is a hint only.
enum DirectUpdate {
  enum Failure: Error { case invalid, unavailable }
  struct Package: Sendable {
    let url: URL
    let build: Int
    let length: Int
    let signature: Data
    func verify(_ bytes:Data, key:Curve25519.Signing.PublicKey) throws {
      guard bytes.count == length, key.isValidSignature(signature,for:bytes) else {throw Failure.invalid}
    }
  }

  static func parse(_ feed:Data, key:Curve25519.Signing.PublicKey, version:String, installed:Int) throws -> Package {
    guard let n=ReleaseNumber(version), n.beta == nil,
          let marker=feed.range(of:Data("<!-- sparkle-signatures:\n".utf8)),
          let trailer=String(data:feed[marker.upperBound...],encoding:.utf8) else {throw Failure.invalid}
    let lines=trailer.split(separator:"\n")
    let body=feed.prefix(marker.lowerBound)
    guard lines.count==3, lines[0].hasPrefix("edSignature: "), lines[1]=="length: \(body.count)", lines[2]=="-->",
          let signature=Data(base64Encoded:String(lines[0].dropFirst("edSignature: ".count))),
          key.isValidSignature(signature,for:body) else {throw Failure.invalid}
    let xml=try XMLDocument(data:body,options:[.nodeLoadExternalEntitiesNever])
    guard let channel=xml.rootElement()?.elements(forName:"channel").first,
          channel.elements(forName:"sparkle:bundleIdentifier").first?.stringValue=="com.sirrcartierr.scarrlett",
          let entry=channel.elements(forName:"item").first(where:{
            $0.elements(forName:"sparkle:shortVersionString").first?.stringValue==version
          }),
          let build=Int(entry.elements(forName:"sparkle:version").first?.stringValue ?? ""), build>installed,
          let file=entry.elements(forName:"enclosure").first,
          let link=file.attribute(forName:"url")?.stringValue,
          link=="https://github.com/SirrCartierr/Scarrlett/releases/download/v\(version)/Scarrlett-\(version).zip",
          let url=URL(string:link),
          let size=Int(file.attribute(forName:"length")?.stringValue ?? ""), (1...150_000_000).contains(size),
          let sig=Data(base64Encoded:file.attribute(forName:"sparkle:edSignature")?.stringValue ?? "")
    else {throw Failure.invalid}
    return Package(url:url,build:build,length:size,signature:sig)
  }

  static func fetch(_ url:URL) async throws -> Data {
    let (data,response)=try await URLSession.shared.data(for:URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:90))
    guard let http=response as? HTTPURLResponse,http.statusCode==200,http.url?.scheme=="https" else {throw Failure.unavailable}
    return data
  }

  static func unpack(_ bytes:Data, package:Package, key:Curve25519.Signing.PublicKey,
                     version:String, directory:URL) throws -> URL {
    try package.verify(bytes,key:key)
    let archive=directory.appendingPathComponent("update.zip")
    try bytes.write(to:archive,options:.withoutOverwriting)
    let task=Process()
    task.executableURL=URL(fileURLWithPath:"/usr/bin/ditto")
    task.arguments=["-x","-k",archive.path,directory.path]
    try task.run()
    task.waitUntilExit()
    let app=directory.appendingPathComponent("Scarrlett.app")
    let os=ProcessInfo.processInfo.operatingSystemVersion
    let currentOS="\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
    var code:SecStaticCode?
    guard task.terminationStatus==0,
          SecStaticCodeCreateWithPath(app as CFURL,[],&code)==errSecSuccess,let code,
          SecStaticCodeCheckValidity(code,SecCSFlags(rawValue:kSecCSCheckNestedCode | kSecCSStrictValidate),nil)==errSecSuccess,
          let bundle=Bundle(url:app),bundle.bundleIdentifier=="com.sirrcartierr.scarrlett",
          bundle.infoDictionary?["CFBundleVersion"] as? String==String(package.build),
          bundle.infoDictionary?["CFBundleShortVersionString"] as? String==version,
          bundle.infoDictionary?["SUPublicEDKey"] as? String==key.rawRepresentation.base64EncodedString(),
          let minimum=bundle.infoDictionary?["LSMinimumSystemVersion"] as? String,
          minimum.compare(currentOS,options:.numeric) != .orderedDescending
    else {throw Failure.invalid}
    return app
  }

  static func stage(version:String, installed:Int, publicKey:String, directory:URL) async throws -> URL {
    guard let data=Data(base64Encoded:publicKey) else {throw Failure.invalid}
    let key=try Curve25519.Signing.PublicKey(rawRepresentation:data)
    let feed=try await fetch(URL(string:"https://github.com/SirrCartierr/Scarrlett/releases/download/v\(version)/appcast.xml")!)
    let package=try parse(feed,key:key,version:version,installed:installed)
    let bytes=try await fetch(package.url)
    return try unpack(bytes,package:package,key:key,version:version,directory:directory)
  }

  static func swap(_ current:URL,_ next:URL) throws {
    guard renamex_np(current.path,next.path,UInt32(RENAME_SWAP))==0 else {throw Failure.unavailable}
  }
}
