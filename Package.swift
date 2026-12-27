// swift-tools-version: 5.10
import PackageDescription

let settings: [SwiftSetting] = [.enableUpcomingFeature("BareSlashRegexLiterals")]

let package = Package(
    name: "VioletToolBox",
    platforms: [.macOS(.v14)],
    targets: [
        .systemLibrary(name: "CBzip2"),
        .target(name: "VioletCore", dependencies: ["CBzip2"], swiftSettings: settings),
        .executableTarget(name: "VioletApp", dependencies: ["VioletCore"], swiftSettings: settings),
        .testTarget(name: "VioletCoreTests", dependencies: ["VioletCore"], swiftSettings: settings),
        .testTarget(name: "VioletAppTests", dependencies: ["VioletApp"], swiftSettings: settings)
    ]
)
