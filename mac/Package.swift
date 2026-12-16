// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "EdgeMac",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "EdgeMac")]
)
