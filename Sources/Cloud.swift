import AuthenticationServices
import CryptoKit
import Security
import SwiftUI

struct CloudSession:Codable,Sendable {
  struct User:Codable,Sendable {let id:UUID;let email:String?}
  let access_token:String
  let refresh_token:String
  let expires_at:Double
  let user:User
}

// Show only the failed stage. Never log callback URLs, codes or browser errors.
enum LoginFailure:String,Error {
  case route="Google returned to an unexpected address. Reopen Account and try again."
  case denied="The sign-in provider declined the request. Check that you have tester access."
  case missing="Google returned without a sign-in code. Try signing in again."
  case ambiguous="The sign-in reply contained conflicting credentials. Start a new sign-in."
  case expired="The sign-in code expired or was already used. Start a new sign-in."
  case service="The account service could not finish sign-in. Try again in a moment."
  case response="The account service returned an unreadable session. Update Scarrlett and try again."
  case disconnected="Couldn’t reach the account service. Your local library is still available."
}

// The publishable key identifies the client only. PostgreSQL decides ownership
// from the verified access token. No service-role or Google secret in the app.
enum Cloud {
  static let base="https://allmhlflwwarclxakqhc.supabase.co"
  static let publishable="sb_publishable_Bu_ExAyf1_oq3WbIXF5dqQ_nPWjNQLH"
  static let callback="com.sirrcartierr.scarrlett://oauth/return"
  static let session:URLSession = {
    let configuration=URLSessionConfiguration.ephemeral
    configuration.httpCookieStorage=nil
    configuration.urlCache=nil
    configuration.timeoutIntervalForRequest=20
    configuration.timeoutIntervalForResource=45
    return URLSession(configuration:configuration,delegate:NoRedirects(),delegateQueue:nil)
  }()
  final class NoRedirects:NSObject,URLSessionTaskDelegate {
    func urlSession(_ session:URLSession,task:URLSessionTask,willPerformHTTPRedirection response:HTTPURLResponse,newRequest request:URLRequest,completionHandler:@escaping @Sendable(URLRequest?)->Void){completionHandler(nil)}
  }
  static func request(_ path:String,body:Data?=nil,token:String?=nil)async throws->Data {
    var r=URLRequest(url:URL(string:base+path)!)
    r.httpMethod=body == nil ? "GET":"POST"
    r.setValue(publishable,forHTTPHeaderField:"apikey")
    if let token {r.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")}
    r.setValue("application/json",forHTTPHeaderField:"Content-Type")
    r.httpBody=body
    let (data,response)=try await session.data(for:r)
    guard let result=response as? HTTPURLResponse else{throw StoreFailure.offline}
    if path=="/auth/v1/token?grant_type=pkce",!(200...299).contains(result.statusCode) {
      if [400,401,403,422].contains(result.statusCode) {throw LoginFailure.expired}
      throw LoginFailure.service
    }
    if [401,403].contains(result.statusCode) || (result.statusCode==400 && path.contains("refresh_token")) {throw StoreFailure.expired}
    guard (200...299).contains(result.statusCode) else {throw StoreFailure.offline}
    return data
  }
  static func googleEnabled()async throws->Bool {
    let data=try await request("/auth/v1/settings")
    let settings=try JSONSerialization.jsonObject(with:data) as? [String:Any]
    return (settings?["external"] as? [String:Any])?["google"] as? Bool == true
  }
  static func token(_ grant:String,_ fields:[String:String])async throws->CloudSession {
    let data=try await request("/auth/v1/token?grant_type="+grant,body:JSONEncoder().encode(fields))
    return try JSONDecoder().decode(CloudSession.self,from:data)
  }
  struct Push:Encodable {let since:Int64;let edits:[Mutation]}
  static func sync(_ token:String,cursor:Int64,changes:[Mutation])async throws->SyncBatch {
    let data=try await request("/rest/v1/rpc/scarrlett_sync_v1",body:JSONEncoder().encode(Push(since:cursor,edits:changes)),token:token)
    return try JSONDecoder().decode(SyncBatch.self,from:data)
  }
  static func verifier()throws->String {
    var bytes=[UInt8](repeating:0,count:48)
    guard SecRandomCopyBytes(kSecRandomDefault,bytes.count,&bytes)==errSecSuccess else{throw StoreFailure.invalid}
    return safe(Data(bytes))
  }
  static func safe(_ data:Data)->String {
    data.base64EncodedString().replacingOccurrences(of:"+",with:"-").replacingOccurrences(of:"/",with:"_").replacingOccurrences(of:"=",with:"")
  }
  static func loginURL(_ verifier:String)->URL {
    var u=URLComponents(string:base+"/auth/v1/authorize")!
    u.queryItems=[.init(name:"provider",value:"google"),.init(name:"redirect_to",value:callback),
                  .init(name:"code_challenge",value:safe(Data(SHA256.hash(data:Data(verifier.utf8))))),
                  .init(name:"code_challenge_method",value:"s256"),.init(name:"prompt",value:"select_account")]
    return u.url!
  }
  static func code(_ url:URL)throws->String {
    guard let parts=URLComponents(url:url,resolvingAgainstBaseURL:false),
          parts.scheme?.lowercased()=="com.sirrcartierr.scarrlett",
          parts.host?.lowercased()=="oauth",parts.percentEncodedPath=="/return",
          parts.user==nil,parts.password==nil,parts.port==nil else{throw LoginFailure.route}
    // The browser may append an empty hash or auxiliary parameters. Only
    // exchange one query code, using the secret verifier from this attempt.
    let fields=parts.queryItems ?? []
    let fragment=URLComponents(string:"https://localhost/?"+(parts.percentEncodedFragment ?? ""))?.queryItems ?? []
    let all=fields+fragment
    if all.contains(where:{["error","error_code","error_description"].contains($0.name)}) {throw LoginFailure.denied}
    guard !all.contains(where:{["access_token","refresh_token","id_token","provider_token"].contains($0.name)}),
          !fragment.contains(where:{$0.name=="code"}) else{throw LoginFailure.ambiguous}
    let codes=fields.filter{$0.name=="code"}
    guard codes.count<=1 else{throw LoginFailure.ambiguous}
    guard let code=codes.first?.value,!code.isEmpty,code.utf8.count<=1024 else{throw LoginFailure.missing}
    return code
  }
}

// Keep automatic operations silent, including background token refreshes.
// Never cache tokens or a failed lookup across processes.
@MainActor enum SavedAccess {
  private struct Item: Hashable { let service: String; let account: String }
  private static var refused = Set<Item>()
  private static func item(_ q:[String:Any]) -> Item? {
    guard let s=q[kSecAttrService as String] as? String,
          let a=q[kSecAttrAccount as String] as? String else {return nil}
    return Item(service:s,account:a)
  }
  static func quiet(_ operation: () -> OSStatus) -> OSStatus {
    var previous = DarwinBoolean(false)
    guard SecKeychainGetUserInteractionAllowed(&previous) == errSecSuccess,
          SecKeychainSetUserInteractionAllowed(false) == errSecSuccess else {
      return errSecInteractionNotAllowed
    }
    defer { SecKeychainSetUserInteractionAllowed(previous.boolValue) }
    return operation()
  }
  static func read(_ query:[String:Any], _ value:inout CFTypeRef?, interactive:Bool) -> OSStatus {
    guard let key=item(query) else {return errSecParam}
    if !interactive && refused.contains(key) {return errSecInteractionNotAllowed}
    let status:OSStatus
    if interactive {
      status=SecItemCopyMatching(query as CFDictionary,&value)
    } else {
      status=quiet {
        var q=query
        q[kSecUseAuthenticationUI as String]=kSecUseAuthenticationUIFail
        return SecItemCopyMatching(q as CFDictionary,&value)
      }
    }
    if status == errSecAuthFailed || status == errSecUserCanceled || (interactive && status == errSecInteractionNotAllowed) {
      refused.insert(key)
    } else if status == errSecSuccess || status == errSecItemNotFound {
      refused.remove(key)
    }
    return status
  }
  static func update(_ query:[String:Any], _ values:[String:Any]) -> OSStatus {
    quiet { SecItemUpdate(query as CFDictionary,values as CFDictionary) }
  }
  static let tip = "To remember this build, choose Always Allow in the macOS prompt for Scarrlett. Allow works once."
}

enum Credential {
  enum Access: Error { case locked }
  static var query:[String:Any] {
    [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"com.sirrcartierr.scarrlett.auth",kSecAttrAccount as String:Cloud.base]
  }
  @MainActor static func load(interactive: Bool = false)throws->CloudSession? {
    var q=query; q[kSecReturnData as String]=true
    var value:CFTypeRef?
    let status=SavedAccess.read(q, &value, interactive: interactive)
    if status == errSecInteractionNotAllowed || status == errSecUserCanceled || status == errSecAuthFailed { throw Access.locked }
    if status==errSecItemNotFound {return nil}
    guard status==errSecSuccess,let data=value as? Data else{throw StoreFailure.write}
    return try JSONDecoder().decode(CloudSession.self,from:data)
  }
  enum Write { case silentUpdate, update, create }
  static func writeSession(background:Bool,perform:(Write)->OSStatus)->OSStatus {
    let status=perform(.silentUpdate)
    guard !background else {return status}
    switch status {
    case errSecItemNotFound: return perform(.create)
    case errSecInteractionNotAllowed,errSecAuthFailed: return perform(.update)
    default: return status
    }
  }
  @MainActor static func save(_ session:CloudSession?, background:Bool = false)throws {
    guard let session else {
      let status=SecItemDelete(query as CFDictionary)
      guard [errSecSuccess,errSecItemNotFound].contains(status) else {throw StoreFailure.write}
      return
    }
    let values:[String:Any]=[kSecValueData as String:try JSONEncoder().encode(session),kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
    // Probe silently. Only one foreground operation can ask for access.
    let status=writeSession(background:background) { operation in
      switch operation {
      case .silentUpdate: return SavedAccess.update(query,values)
      case .update: return SecItemUpdate(query as CFDictionary,values as CFDictionary)
      case .create:
        var entry=query.merging(values){_,v in v}
        entry[kSecAttrLabel as String]="Scarrlett account"
        return SecItemAdd(entry as CFDictionary,nil)
      }
    }
    guard status==errSecSuccess else{throw StoreFailure.write}
  }
}
@MainActor final class LoginWindow:NSObject,ASWebAuthenticationPresentationContextProviding {
  weak var anchor:NSWindow?
  private var web:ASWebAuthenticationSession?
  private var attempt:UUID?
  private var waiting:CheckedContinuation<URL,Error>?

  // Safari may finish on its XPC queue. Never infer MainActor isolation on
  // this Objective-C callback. Move only the URL to the active login task.
  nonisolated static func completion(_ receive:@escaping @MainActor @Sendable (URL?)->Void)
    -> @Sendable (URL?,Error?)->Void {
    { @Sendable url,_ in
      Task { @MainActor in receive(url) }
    }
  }
  private func finish(_ id:UUID,url:URL?,error:Error=CancellationError()) {
    guard attempt==id,let pending=waiting else{return}
    attempt=nil;waiting=nil;web=nil
    if let url {pending.resume(returning:url)}
    else {pending.resume(throwing:error)}
  }
  func cancel() {
    guard let attempt else{return}
    web?.cancel()
    finish(attempt,url:nil)
  }
  func presentationAnchor(for session:ASWebAuthenticationSession)->ASPresentationAnchor {
    anchor ?? NSApp.keyWindow ?? NSApp.mainWindow ?? ASPresentationAnchor()
  }
  func authenticate()async throws->CloudSession {
    guard web==nil else{throw StoreFailure.invalid}
    guard try await Cloud.googleEnabled() else{throw StoreFailure.noConfig}
    try Task.checkCancellation()
    let verifier=try Cloud.verifier()
    let id=UUID()
    let timeout=Task { @MainActor [weak self] in
      try? await Task.sleep(for:.seconds(300))
      if !Task.isCancelled,self?.attempt==id {self?.cancel()}
    }
    defer {timeout.cancel()}
    let returned:URL=try await withCheckedThrowingContinuation { continuation in
      attempt=id;waiting=continuation
      let callback=Self.completion { [weak self] url in self?.finish(id,url:url) }
      let auth=ASWebAuthenticationSession(url:Cloud.loginURL(verifier),
        callback:.customScheme("com.sirrcartierr.scarrlett"),completionHandler:callback)
      auth.presentationContextProvider=self
      auth.prefersEphemeralWebBrowserSession=true
      web=auth
      if !auth.start() {finish(id,url:nil,error:StoreFailure.invalid)}
    }
    timeout.cancel()
    try Task.checkCancellation()
    let code=try Cloud.code(returned)
    do {
      return try await Cloud.token("pkce",["auth_code":code,"code_verifier":verifier])
    } catch is DecodingError {throw LoginFailure.response}
      catch is URLError {throw LoginFailure.disconnected}
  }
}

@MainActor @Observable final class Accounts {
  let guest:Player
  var player:Player
  var session:CloudSession?
  var showingSettings=false
  var compactList=false
  var editingProfile=false
  var signingIn=false
  var closeRequest=0
  func attachPlayer(_ window:NSWindow) {
    login.anchor=window
    window.isMovableByWindowBackground=false
  }
  func cancelLogin() {
    guard signingIn else{return}
    work?.cancel()
    login.cancel()
  }
  func closeSettings() {
    if editingProfile { closeRequest += 1; return }
    showingSettings=false
    settingsQuery=""
    Updates.shared.panel=false
  }
  var profileConflict:RemoteProfile?
  var pendingProfile:Bool {store.defaults.bool(forKey:"profile.pending")}
  func saveProfile(_ name:String,_ photo:Data) {
    let d=store.defaults
    d.set(name,forKey:"profile.name")
    d.set(photo,forKey:"profile.photo")
    if session != nil {
      d.set(true,forKey:"profile.pending")
      sync()
    }
  }
  func resolveProfile(local:Bool){
    guard let remote=profileConflict else{return}
    let d=store.defaults
    d.set(remote.revision,forKey:"profile.revision")
    if !local {remote.apply(to:d)}
    profileConflict=nil
    sync()
  }
  var settingsPage = SettingsPage.profile
  var settingsQuery = ""
  func selectSettings(_ page:SettingsPage) {
    guard !editingProfile else{return}
    compactList=false
    showingSettings=true
    settingsQuery=""
    settingsPage=page
  }
  var editFromSettings=false
  var busy=false
  var note=""
  var needsUnlock=false
  private(set) var pendingSessionSave=false
  func saveSession() {
    guard pendingSessionSave,!busy,let session else {return}
    do {
      try Credential.save(session)
      pendingSessionSave=false
      note="Session saved."
    } catch {note="Session is still in memory. Try saving again before quitting."}
  }
  var mergePrompt=false
  var lastSync:Date?
  private let login=LoginWindow()
  @ObservationIgnored private var work:Task<Void,Never>?
  @ObservationIgnored private var debounce:Task<Void,Never>?
  @ObservationIgnored private var generation=UUID()
  private var retry=0
  static func make(_ owner:UUID?=nil)->Player {
    let base=URL.applicationSupportDirectory.appending(path:"Scarrlett")
    let path=owner.map{base.appending(path:"Accounts/"+$0.uuidString)} ?? base
    let storage=owner.map{UserDefaults(suiteName:"com.sirrcartierr.scarrlett."+$0.uuidString)!} ?? .standard
    Palette.migrate(storage)
    let library=CollectionStore(directory:path,defaults:storage,owner:owner)
    let likes=Likes(storage,directory:path.appending(path:"Covers"))
    return Player(library:library,likes:likes,choices:LyricChoices(directory:path.appending(path:"Matches")))
  }
  init(guest preview:Player?=nil) {
    let local=preview ?? Self.make()
    guest=local;player=local
    if preview != nil {return}
    defer {
      if !needsUnlock {player.resumeOnLaunch()}
      if let tab=Destination(rawValue:store.defaults.string(forKey:"startup") ?? "Home"){
        player.browser.select(tab)
      }
    }
    do {
      if let stored=try Credential.load() {
        session=stored
        player=Self.make(stored.user.id)
        bind()
      }
    } catch Credential.Access.locked { needsUnlock=true }
    catch {note="Couldn’t open your session in Keychain. Sign in again."}
  }
  func unlockAccount() {
    guard needsUnlock, !busy, session == nil else { return }
    // The system dialog can pump a nested event loop. Both unlock buttons
    // must share a single in-flight request, including during cancellation.
    busy=true
    do {
      guard let stored = try Credential.load(interactive: true) else {
        busy=false
        needsUnlock=false
        note="Saved account unavailable. Sign in again."
        return
      }
      busy=false
      let next=Self.make(stored.user.id)
      guard next.library.available else {note="Couldn’t open your library.";return}
      player.library.changed=nil
      player.detach()
      generation=UUID()
      session=stored
      player=next
      needsUnlock=false
      note=""
      bind()
    } catch { busy=false; note="Account still locked. You can keep listening as a guest." }
  }
  var store:CollectionStore {player.library}
  private func bind() {
    let old=generation
    store.changed={ [weak self] in
      guard let self,self.generation==old else{return}
      self.schedule()
    }
    player.onNetworkReturn={ [weak self] in self?.sync() }
    sync()
  }
  func signIn() {
    if needsUnlock { unlockAccount(); return }
    guard !busy else{return}
    busy=true;signingIn=true;note=""
    let mark=generation
    work=Task {
      defer {signingIn=false;if generation==mark{busy=false}}
      do {
        let fresh=try await login.authenticate()
        guard generation==mark,!Task.isCancelled else{return}
        if let current=session,current.user.id != fresh.user.id {
          note="Sign in to the original account to sync pending edits first.";return
        }
        let next=Self.make(fresh.user.id)
        guard next.library.available else {throw StoreFailure.write}
        do {try Credential.save(fresh)} catch {note="Couldn’t save your session in Keychain.";return}
        player.library.changed=nil;player.detach()
        pendingSessionSave=false;generation=UUID();session=fresh;player=next;busy=false;selectSettings(.account);bind()
      } catch is CancellationError {note="Sign-in cancelled."}
      catch StoreFailure.noConfig {note="Google sign-in is awaiting provider setup. Your local library is available."}
      catch StoreFailure.write {note="Couldn’t store the session or open the library on this Mac."}
      catch let failure as LoginFailure {note=failure.rawValue}
      catch is URLError {note=LoginFailure.disconnected.rawValue}
      catch {note="Couldn’t start or complete the browser session. Try signing in again."}
    }
  }
  func schedule(seconds:Int=2) {
    debounce?.cancel()
    debounce=Task { [weak self] in
      try? await Task.sleep(for:.seconds(seconds))
      if !Task.isCancelled {self?.sync()}
    }
  }
  func sync() {
    guard var auth=session,!busy,store.available else{return}
    let mark=generation,db=store
    busy=true;note=""
    work=Task {
      defer {if mark==generation {busy=false}}
      do {
        if auth.expires_at < Date().timeIntervalSince1970+90 {
          let refreshed=try await Cloud.token("refresh_token",["refresh_token":auth.refresh_token])
          guard mark==generation,refreshed.user.id==auth.user.id else{throw StoreFailure.expired}
          auth=refreshed;session=auth
          do { try Credential.save(refreshed,background:true);pendingSessionSave=false }
          catch { pendingSessionSave=true }
        }
        for _ in 0..<500 {
          let sent=Array(db.pending.prefix(100))
          let page=try await Cloud.sync(auth.access_token,cursor:db.cursor,changes:sent)
          guard mark==generation,!Task.isCancelled else{return}
          try db.receive(page,sent:sent)
          if page.changes.count<200 && db.pending.isEmpty {break}
          if page.changes.isEmpty && page.conflicts.isEmpty && !sent.isEmpty {throw StoreFailure.invalid}
        }
        player.restoreLibrary()
        player.pickupRemote()
        let defaults=db.defaults
        let change=ProfileRequest(defaults)
        let data=try await Cloud.request("/rest/v1/rpc/scarrlett_profile_v1",body:JSONEncoder().encode(change),token:auth.access_token)
        guard generation==mark,!Task.isCancelled else{return}
        let remote=try JSONDecoder().decode(RemoteProfile.self,from:data)
        guard remote.valid else{throw StoreFailure.invalid}
        if !remote.accepted && (remote.name != change.display_name || remote.photo != change.photo) {
          profileConflict=remote
          note="Profile changed on another Mac. Choose a version in Account & Sync."
        } else if change == ProfileRequest(defaults) {
          profileConflict=nil
          if remote.revision>0 {remote.apply(to:defaults)}
        }
        if db.pending.isEmpty && db.conflicts.isEmpty {lastSync=Date()}
        if !db.defaults.bool(forKey:"mergeReviewed"),!guest.library.transferable.isEmpty,
            (UserDefaults.standard.string(forKey:"guestClaim") ?? auth.user.id.uuidString)==auth.user.id.uuidString {
          mergePrompt=true
        }
        retry=0
        schedule(seconds:db.pending.isEmpty && (!pendingProfile || profileConflict != nil) ? 120:2)
      } catch StoreFailure.expired {note="Sign in again to resume sync."}
      catch {note="Sync paused. Edits are saved on this Mac.";retry=min(7,retry+1);schedule(seconds:(1<<retry)+Int.random(in:1...4))}
    }
  }
  func merge(_ include:Bool) {
    if include {
      guard store.merge(guest.library.transferable) else{return}
      UserDefaults.standard.set(store.owner?.uuidString,forKey:"guestClaim")
      player.restoreLibrary()
    }
    store.defaults.set(true,forKey:"mergeReviewed");mergePrompt=false
    sync()
  }
  func signOut(all:Bool=false) {
    guard let old=session,!busy else{return}
    guard !pendingProfile,store.pending.isEmpty,store.conflicts.isEmpty else{note="Sync or resolve your pending changes before signing out.";return}
    busy=true;note=""
    let account=store
    work=Task {
      do {
        do {_ = try await Cloud.request("/auth/v1/logout?scope="+(all ? "global":"local"),body:Data("{}".utf8),token:old.access_token)}
        catch {if all {note="Couldn’t sign out all devices. Try again online.";busy=false;return}
          note="Signed out locally. The remote session could not be revoked."}
        guard account.pending.isEmpty,account.conflicts.isEmpty else{
          note="Sign in again to finish syncing your latest changes."
          busy=false
          return
        }
        try Credential.save(nil)
        generation=UUID();debounce?.cancel();account.changed=nil;player.detach()
        account.defaults.removePersistentDomain(forName:"com.sirrcartierr.scarrlett."+old.user.id.uuidString)
        pendingSessionSave=false;session=nil;profileConflict=nil;mergePrompt=false;lastSync=nil
        player=guest;busy=false
        do {try FileManager.default.removeItem(at:account.directory)}
        catch {note="Signed out. Local cached files could not be fully removed."}
      } catch {busy=false;note="Couldn’t clear the session from Keychain."}
    }
  }
}

struct ProfileRequest:Encodable,Equatable {
  let expected:Int?
  let display_name:String?
  let photo:Data?
  init(_ d:UserDefaults){
    let push=d.bool(forKey:"profile.pending")
    expected=push ? d.integer(forKey:"profile.revision"):nil
    display_name=push ? (d.string(forKey:"profile.name") ?? ""):nil
    photo=push ? (d.data(forKey:"profile.photo") ?? Data()):nil
  }
}
struct RemoteProfile:Decodable {
  let revision:Int,name:String,photo:Data,accepted:Bool
  var valid:Bool {
    guard revision>=0,name.count<=60,photo.count<=300000 else{return false}
    if photo.isEmpty {return true}
    guard let src=CGImageSourceCreateWithData(photo as CFData,nil),
          CGImageSourceGetCount(src)==1,
          let props=CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
          let w=props[kCGImagePropertyPixelWidth] as? Int,let h=props[kCGImagePropertyPixelHeight] as? Int else{return false}
    return (1...384).contains(w) && (1...384).contains(h)
  }
  func apply(to d:UserDefaults){
    d.set(name,forKey:"profile.name")
    d.set(photo,forKey:"profile.photo")
    d.set(revision,forKey:"profile.revision")
    d.set(false,forKey:"profile.pending")
  }
}
