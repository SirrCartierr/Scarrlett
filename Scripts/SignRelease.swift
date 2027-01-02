import Foundation
import CryptoKit
import Security

// Publisher only. Keep the original signing identity so earlier installs trust upgrades.
typealias SigningKey = Curve25519.Signing.PrivateKey
enum SigningError: Error { case credential, mismatch, arguments, verification }
// Keep the original lookup identifiers for existing publisher installations.
// The display label is independent of the key, its access policy and the feed.
func signingItem() -> [String:Any] {
  [
    kSecClass as String:kSecClassGenericPassword,
    kSecAttrService as String:"https://sparkle-project.org",
    kSecAttrAccount as String:"com.sirrcartierr.scarrlett"
  ]
}
func renameLegacyLabel() throws {
  var query=signingItem()
  query[kSecAttrLabel as String]="Private key for signing Sparkle updates"
  let changes=[kSecAttrLabel as String:"Scarrlett release signing key"]
  let status=SecItemUpdate(query as CFDictionary,changes as CFDictionary)
  guard status==errSecSuccess else {
    print("Label unchanged (status \(status)).")
    throw SigningError.credential
  }
  print("Updated the Scarrlett signing item label.")
}
func publisherKey(expected: String) throws -> SigningKey {
  var query=signingItem()
  query[kSecReturnData as String]=true
  var item: CFTypeRef?
  let result=SecItemCopyMatching(query as CFDictionary,&item)
  guard result == errSecSuccess else {
    print("Keychain status", result, SecCopyErrorMessageString(result,nil) as String? ?? "")
    exit(1)
  }
  guard let encoded=item as? Data, let seed=Data(base64Encoded:encoded), seed.count==32
  else {throw SigningError.credential}
  let key=try SigningKey(rawRepresentation:seed)
  guard key.publicKey.rawRepresentation.base64EncodedString()==expected else {throw SigningError.mismatch}
  return key
}

func feed(_ key:SigningKey,_ zip:Data,_ version:String,_ build:String,_ notes:String) throws -> Data {
  func sign(_ data:Data) throws -> String {
    let signature=try key.signature(for:data)
    guard key.publicKey.isValidSignature(signature,for:data) else {throw SigningError.verification}
    return signature.base64EncodedString()
  }
  let safe=notes.replacingOccurrences(of:"]]>",with:"]]]]><![CDATA[>")
  let body=Data("""
  <?xml version="1.0" encoding="UTF-8"?>
  <rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" version="2.0">
  <channel>
  <title>Scarrlett</title>
  <sparkle:bundleIdentifier>com.sirrcartierr.scarrlett</sparkle:bundleIdentifier>
  <item>
  <title>\(version)</title>
  <sparkle:version>\(build)</sparkle:version>
  <sparkle:shortVersionString>\(version)</sparkle:shortVersionString>
  <sparkle:minimumSystemVersion>26.0</sparkle:minimumSystemVersion>
  <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
  <description sparkle:format="plain-text"><![CDATA[\(safe)]]></description>
  <enclosure url="https://github.com/SirrCartierr/Scarrlett/releases/download/v\(version)/Scarrlett-\(version).zip" length="\(zip.count)" type="application/octet-stream" sparkle:edSignature="\(try sign(zip))"/>
  </item>
  </channel>
  </rss>
  """.utf8)
  return body + Data("<!-- sparkle-signatures:\nedSignature: \(try sign(body))\nlength: \(body.count)\n-->\n".utf8)
}

let args=CommandLine.arguments
if args.count==2 && args[1]=="--rename-legacy-label" {
  do {try renameLegacyLabel()} catch {exit(1)}
} else if args.count==2 && args[1]=="--test" {
  let key=SigningKey()
  let data=try feed(key,Data("fixture".utf8),"1.5.7","60","A & B ]]>")
  _ = try XMLDocument(data:data,options:.nodeLoadExternalEntitiesNever)
  print("PASS temporary release signatures and XML")
} else {
  guard args.count==5, args[2].wholeMatch(of:/[0-9]+\.[0-9]+\.[0-9]+/) != nil,
        Int(args[3]) != nil else {throw SigningError.arguments}
  let out=URL(fileURLWithPath:args[1])
  let base=out.appendingPathComponent("Scarrlett-"+args[2])
  let zip=try Data(contentsOf:base.appendingPathExtension("zip"))
  let notes=try String(contentsOf:base.appendingPathExtension("txt"),encoding:.utf8)
  let key=try publisherKey(expected:args[4])
  try feed(key,zip,args[2],args[3],notes).write(to:out.appendingPathComponent("appcast.xml"),options:.atomic)
}
