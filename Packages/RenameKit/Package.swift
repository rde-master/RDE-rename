// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "RenameKit",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "Changelog", targets: ["Changelog"])
    ],
    targets: [
        .target(name: "Changelog"),
        .testTarget(name: "ChangelogTests", dependencies: ["Changelog"]),
    ]
)
