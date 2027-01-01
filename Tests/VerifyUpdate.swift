// swift Tests/VerifyUpdate.swift <extracted Scarrlett.app> <appcast.xml> <release.zip>
import Foundation
import CryptoKit
let args = CommandLine.arguments
let plist = NSDictionary(contentsOfFile:args[1]+"/Contents/Info.plist")!
let key = try Curve25519.Signing.PublicKey(rawRepresentation:Data(base64Encoded:plist["SUPublicEDKey"] as! String)!)
let feed = try String(contentsOfFile:args[2],encoding:.utf8)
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
