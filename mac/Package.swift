// swift-tools-version:6.0
import PackageDescription
let package = Package(name: "EdgeMac", platforms: [.macOS(.v14)],
  targets: [.executableTarget(name: "EdgeMac", swiftSettings: [.swiftLanguageMode(.v5)])])
