// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RenameKit",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "Changelog", targets: ["Changelog"]),
        .library(name: "RenameKit", targets: ["Parser", "MediaProbe", "FileOps", "Naming"]),
    ],
    targets: [
        .target(name: "Changelog"),
        .target(name: "Parser"),
        .target(name: "FileOps"),
        .target(name: "Naming"),
        .target(name: "MediaProbe", dependencies: ["MediaInfo"]),
        .binaryTarget(name: "MediaInfo", path: "Vendor/MediaInfo/MediaInfo.xcframework"),
        .testTarget(name: "ChangelogTests", dependencies: ["Changelog"]),
        .testTarget(name: "ParserTests", dependencies: ["Parser"]),
        .testTarget(name: "NamingTests", dependencies: ["Naming"]),
        .testTarget(name: "FileOpsTests", dependencies: ["FileOps"]),
        .testTarget(name: "MediaProbeTests", dependencies: ["MediaProbe"], resources: [.copy("Fixtures")]),
    ]
)
