import Foundation
import Security

@main @MainActor struct QuietAccessTest {
  static func main() {
    guard CommandLine.arguments.count==3,let owner=UUID(uuidString:CommandLine.arguments[2]) else {fatalError()}
    let q:[String:Any]=[kSecClass as String:kSecClassGenericPassword,
      kSecAttrService as String:"com.sirrcartierr.scarrlett.test.quiet",
      kSecAttrAccount as String:owner.uuidString]
    let data=Data("test".utf8)
    var read=q
    read[kSecReturnData as String]=true
    var result:CFTypeRef?
    switch CommandLine.arguments[1] {
    case "create":
      var add=q
      add[kSecValueData as String]=data
      precondition(SavedAccess.quiet {SecItemAdd(add as CFDictionary,nil)} == errSecSuccess)
    case "cleanup":
      precondition(SavedAccess.quiet {SecItemDelete(q as CFDictionary)} == errSecSuccess)
    case "changed":
      let status=SavedAccess.read(read,&result,interactive:false)
      print("Changed executable quiet status",status)
      precondition(status != errSecSuccess && result == nil)
    case "restore":
      precondition(SavedAccess.read(read,&result,interactive:false)==errSecSuccess && result as? Data == data)
      precondition(SavedAccess.update(q,[kSecValueData as String:Data("new".utf8)])==errSecSuccess)
      precondition(SavedAccess.read(read,&result,interactive:false)==errSecSuccess && result as? Data == Data("new".utf8))
    default: fatalError()
    }
    print("PASS",CommandLine.arguments[1])
  }
}
