// swift Tests/VerifyUpdate.swift <extracted Scarrlett.app> <appcast.xml> <release.zip>
import Foundation
import CryptoKit
let args = CommandLine.arguments
let plist = NSDictionary(contentsOfFile:args[1]+"/Contents/Info.plist")!
let key = try Curve25519.Signing.PublicKey(rawRepresentation:Data(base64Encoded:plist["SUPublicEDKey"] as! String)!)
let feed = try String(contentsOfFile:args[2],encoding:.utf8)
// Verify the exact signed bytes without opening the publisher's Keychain.
let bytes = try Data(contentsOf: URL(fileURLWithPath: args[2]))
let marker = Data("<!-- sparkle-signatures:\n".utf8)
guard let boundary = bytes.range(of: marker),
      let trailer = String(data: bytes[boundary.upperBound...], encoding: .utf8)
else { fatalError("Missing feed signature") }
let lines = trailer.split(separator: "\n")
precondition(lines.count == 3 && lines[0].hasPrefix("edSignature: ") &&
             lines[1] == "length: \(boundary.lowerBound)" && lines[2] == "-->")
let feedSignature = Data(base64Encoded: String(lines[0].dropFirst("edSignature: ".count)))!
precondition(key.isValidSignature(feedSignature, for: bytes.prefix(boundary.lowerBound)))
print("PASS feed signed with embedded key.")
let zip = try Data(contentsOf:URL(fileURLWithPath:args[3]))
let version = plist["CFBundleShortVersionString"] as! String
let build = plist["CFBundleVersion"] as! String
precondition(feed.contains("<sparkle:version>\(build)</sparkle:version>"))
precondition(feed.contains("/download/v\(version)/Scarrlett-\(version).zip"))
let sig = feed.components(separatedBy:"sparkle:edSignature=\"")[1].prefix(while:{$0 != "\""})
let signature = Data(base64Encoded:String(sig))!
precondition(key.isValidSignature(signature,for:zip))
var changed = zip
changed[0] ^= 1
precondition(!key.isValidSignature(signature,for:changed))
print("PASS release ZIP signed with embedded key. Modified ZIP rejected.")
