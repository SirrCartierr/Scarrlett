// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "Scarrlett", platforms: [.macOS(.v26)], targets: [
    .executableTarget(name: "Scarrlett", path: "Sources", exclude: ["Scarrlett.xcassets"])
])
