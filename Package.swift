// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "Scarrlett", defaultLocalization:"en", platforms: [.macOS(.v26)], targets: [
    .executableTarget(name: "Scarrlett", path: "Sources", exclude: ["Scarrlett.xcassets"], resources:[.process("ms.lproj"),.process("en.lproj")])
])
