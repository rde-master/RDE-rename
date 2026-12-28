// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RenameKit",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "Changelog", targets: ["Changelog"]),
        .library(name: "RenameKit", targets: ["Parser", "MediaProbe", "FileOps", "Naming", "Storage", "Providers", "Matching"]),
    ],
    targets: [
        .target(name: "Changelog"),
        .target(name: "Parser"),
        .target(name: "FileOps", dependencies: ["Parser", "Naming", "Storage", "Matching"]),
        .target(name: "Naming"),
        .target(name: "Storage"),
        .target(name: "Providers", dependencies: ["Storage"]),
        .target(name: "Matching", dependencies: ["Parser", "Providers", "Naming", "MediaProbe"]),
        .target(name: "MediaProbe", dependencies: ["MediaInfo"]),
        .binaryTarget(name: "MediaInfo", path: "Vendor/MediaInfo/MediaInfo.xcframework"),
        .testTarget(name: "ChangelogTests", dependencies: ["Changelog"]),
        .testTarget(name: "ParserTests", dependencies: ["Parser"]),
        .testTarget(name: "StorageTests", dependencies: ["Storage"]),
        .testTarget(name: "ProvidersTests", dependencies: ["Providers"]),
        .testTarget(name: "MatchingTests", dependencies: ["Matching"]),
        .testTarget(name: "NamingTests", dependencies: ["Naming"]),
        .testTarget(name: "FileOpsTests", dependencies: ["FileOps"]),
        .testTarget(name: "MediaProbeTests", dependencies: ["MediaProbe"], resources: [.copy("Fixtures")]),
    ]
)
