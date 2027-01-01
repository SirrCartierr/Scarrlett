// Compile with the app sources in place of the app entry point.
// Only the generated test account is touched. No live sign-ins or networking.
import Foundation
import Security

@main @MainActor struct SharedUnlockTest {
  static func main() {
    let owner = "test-" + UUID().uuidString
    let pair = ConnectionPair()
    pair.load(owner:owner)
    precondition(!pair.enabled)
    let spotify = Grant(access:"dummy",refresh:"dummy-refresh",expires:.distantFuture)
    let brainz = ListenAccount(token:"dummy-listen",server:"https://example.invalid",name:"test")
    precondition(pair.write(.init(spotify:spotify,brainz:brainz),creating:true))
    defer {
      let q: [String:Any] = [kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:"com.sirrcartierr.scarrlett.connections.v1",
        kSecAttrAccount as String:owner]
      precondition(SecItemDelete(q as CFDictionary) == errSecSuccess)
    }
    let next = ConnectionPair()
    next.load(owner:owner)
    precondition(next.record?.brainz?.token == brainz.token)
    precondition(next.record?.spotify?.refresh == spotify.refresh)
    precondition(!next.write(.init(),creating:true))
    precondition(next.write(.init(spotify:nil,brainz:brainz)))
    pair.load(owner:owner)
    precondition(pair.record?.spotify == nil && pair.record?.brainz?.name == "test")
    pair.load(owner:owner+"-other")
    precondition(!pair.enabled)
    print("PASS shared restore, duplicate protection, independent disconnect and account isolation")
  }
}
