import Foundation
import CryptoKit

@main struct UpdateTest {
  static func main() throws {
    let dir=URL(fileURLWithPath:CommandLine.arguments[1])
    let key=try Curve25519.Signing.PublicKey(rawRepresentation:Data(base64Encoded:try String(contentsOfFile:"Scripts/SparklePublicKey.txt",encoding:.utf8).trimmingCharacters(in:.whitespacesAndNewlines))!)
    var feed=try Data(contentsOf:dir.appendingPathComponent("appcast.xml"))
    let package=try DirectUpdate.parse(feed,key:key,version:"1.5.5",installed:57)
    precondition((try? DirectUpdate.parse(feed,key:key,version:"1.5.5",installed:58)) == nil)
    feed[0] ^= 1
    precondition((try? DirectUpdate.parse(feed,key:key,version:"1.5.5",installed:57)) == nil)
    var zip=try Data(contentsOf:dir.appendingPathComponent("Scarrlett-1.5.5.zip"))
    let fm=FileManager.default
    let temp=fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at:temp,withIntermediateDirectories:false)
    defer {try? fm.removeItem(at:temp)}
    let app=try DirectUpdate.unpack(zip,package:package,key:key,version:"1.5.5",directory:temp)
    zip[0] ^= 1
    precondition((try? package.verify(zip,key:key)) == nil)
    let old=temp.appendingPathComponent("Old.app")
    try fm.createDirectory(at:old,withIntermediateDirectories:false)
    try DirectUpdate.swap(old,app)
    precondition(fm.fileExists(atPath:old.appendingPathComponent("Contents/MacOS/Scarrlett").path))
    try DirectUpdate.swap(old,app)
    precondition(fm.fileExists(atPath:app.appendingPathComponent("Contents/MacOS/Scarrlett").path))
    print("PASS signed archive, feed, rollback, swap, tamper and downgrade rejection")
  }
}
