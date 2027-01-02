import Security
import SwiftUI
@main @MainActor struct Access64 {
  static func main() {
    for silent in [errSecSuccess,errSecItemNotFound,errSecAuthFailed,errSecInteractionNotAllowed,errSecUserCanceled,errSecParam] {
      for background in [true,false] {
        var calls=[Credential.Write]()
        let status=Credential.writeSession(background:background){op in
          calls.append(op)
          return op == .silentUpdate ? silent : errSecUserCanceled
        }
        precondition(calls.first == .silentUpdate)
        if background || ![errSecItemNotFound,errSecAuthFailed,errSecInteractionNotAllowed].contains(silent) {
          precondition(calls.count==1 && status==silent)
        } else {
          precondition(calls.count==2 && status==errSecUserCanceled)
          precondition(calls.last == (silent==errSecItemNotFound ? .create:.update))
        }
      }
    }
    print("PASS 12 session write paths. No interactive background writes. No retry after cancellation.")
  }
}
