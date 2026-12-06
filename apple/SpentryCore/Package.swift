// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "SpentryCore",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "SpentryCore", targets: ["SpentryCore"]),
  ],
  targets: [
    .target(name: "SpentryCore"),
    .executableTarget(name: "spentry-verify", dependencies: ["SpentryCore"]),
    .testTarget(name: "SpentryCoreTests", dependencies: ["SpentryCore"]),
  ]
)
