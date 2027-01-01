// swift-tools-version:6.0
import PackageDescription

let mode: [SwiftSetting] = [.swiftLanguageMode(.v5)]
let package = Package(name: "EdgeMac", platforms: [.macOS(.v14)],
  targets: [
    .executableTarget(name: "EdgeMac", dependencies: ["EdgeKit"], swiftSettings: mode),
    .target(name: "EdgeKit", swiftSettings: mode),
    .testTarget(name: "EdgeKitTests", dependencies: ["EdgeKit"], resources: [.copy("Fixtures")], swiftSettings: mode),
  ])
