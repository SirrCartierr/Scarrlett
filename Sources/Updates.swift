import SwiftUI
#if canImport(Sparkle)
import Sparkle
#endif

struct PublishedVersion:Decodable {
  let tag_name:String
  let prerelease:Bool
  let draft:Bool
  let assets:[Asset]
  struct Asset:Decodable {let name:String}
  func newer(than local:String,preview:Bool=false)->String? {
    guard !prerelease,!draft,tag_name.wholeMatch(of:/v[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}/) != nil else{return nil}
    let v=String(tag_name.dropFirst())
    let remote=v.split(separator:".").compactMap{Int($0)}
    let installed=local.split(separator:".").compactMap{Int($0)}
    guard installed.count==3,installed.lexicographicallyPrecedes(remote) || (preview && local==v),
          assets.contains(where:{$0.name=="Scarrlett-"+v+".zip"}) else{return nil}
    return v
  }
}

@MainActor @Observable final class Updates {
  static let shared=Updates()
  static let releases="https://github.com/SirrCartierr/Scarrlett/releases"
  let preview=Bundle.main.infoDictionary?["ScarrlettPreview"] as? Bool == true
  let version=Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.2.0"
  let build=Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "19"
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
    guard timer==nil else{return}
    #if canImport(Sparkle)
    if let key=Bundle.main.infoDictionary?["SUPublicEDKey"] as? String,!key.isEmpty,
       let url=Bundle.main.infoDictionary?["SUFeedURL"] as? String,url.hasPrefix("https://") {
      delegate.accounts=accounts;delegate.manager=self
      let controller=SPUStandardUpdaterController(startingUpdater:false,updaterDelegate:nil,userDriverDelegate:delegate)
      signed=controller
      controller.startUpdater()
      automatic=controller.updater.automaticallyChecksForUpdates
      unattended=controller.updater.automaticallyDownloadsUpdates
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
    guard !checking,manual || automatic else{return}
    if !manual,let last,Date().timeIntervalSince(last)<86400 {
      if let offered,offered.wholeMatch(of:/[0-9]{1,5}\.[0-9]{1,5}\.[0-9]{1,5}/) != nil,version.compare(offered,options:.numeric) == .orderedAscending || (preview && version==offered), (later ?? .distantPast)<=Date() {newer=offered}
      return
    }
    checking=true
    Task {
      defer {checking=false}
      do {
        let endpoint=URL(string:"https://api.github.com/repos/SirrCartierr/Scarrlett/releases/latest")!
        var request=URLRequest(url:endpoint,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:18)
        request.setValue("Scarrlett/"+version,forHTTPHeaderField:"User-Agent")
        let (data,response)=try await URLSession.shared.data(for:request)
        guard (response as? HTTPURLResponse)?.statusCode==200 else{throw StoreFailure.offline}
        let publication=try JSONDecoder().decode(PublishedVersion.self,from:data)
        guard automatic || manual else{return}
        offered=publication.newer(than:version,preview:preview)
        last=Date()
        UserDefaults.standard.set(last,forKey:"updates.last")
        UserDefaults.standard.set(offered,forKey:"updates.offered")
        if offered != UserDefaults.standard.string(forKey:"updates.deferredVersion") {
          later=nil;UserDefaults.standard.removeObject(forKey:"updates.defer")
        }
        if manual || (later ?? .distantPast)<=Date() {newer=offered}
        message=offered==nil ? "No newer stable Mac release found.":""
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
  var body:some View {
    VStack(alignment:.leading,spacing:15) {
      HStack(spacing:14){
        Image(nsImage:NSApp.applicationIconImage).resizable().frame(width:62,height:62)
        VStack(alignment:.leading){
          Text("Scarrlett").font(.title.bold())
          Text("Version \(model.version)\(model.preview ? " preview" : "") · Build \(model.build)").foregroundStyle(.secondary)
        }
        Spacer()
        if model.checking {ProgressView().controlSize(.small)}
      }
      if let latest=model.newer {
        Text("Scarrlett \(latest) is available").font(.headline)
        if model.enabled {Button("Review Update…"){model.check(manual:true)}}
        else {
          Link("View release and download",destination:URL(string:Updates.releases+"/tag/v"+latest)!)
          Button("Remind Me Tomorrow"){model.deferNotice()}
        }
      } else if !model.message.isEmpty {Text(model.message)}
      Toggle("Check for updates automatically",isOn:$model.automatic)
      if model.enabled {Toggle("Download and install on quit",isOn:$model.unattended).disabled(!model.automatic)}
      else {Text("Checks GitHub daily for stable releases. This build requires manual installation.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)}
      if let last=model.last,!model.enabled {Text("Last checked "+last.formatted()).font(.caption).foregroundStyle(.secondary)}
      HStack {
        Button("Check for Updates…"){model.check(manual:true)}.disabled(model.checking)
        Spacer()
        Button("Done"){model.panel=false}.keyboardShortcut(.cancelAction)
      }.buttonStyle(CollectionButton())
    }.padding(24).frame(width:410).preferredColorScheme(.dark)
  }
}
