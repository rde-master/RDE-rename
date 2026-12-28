// swift-tools-version: 6.2
import PackageDescription

// Eigenes Paket, damit Dependabot Sparkle über eine Package.swift findet.
let package = Package(
    name: "UpdateKit",
    platforms: [.macOS("27.0")],
    products: [
        .library(name: "UpdateKit", targets: ["UpdateKit"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1")
    ],
    targets: [
        .target(name: "UpdateKit", dependencies: [.product(name: "Sparkle", package: "Sparkle")])
    ]
)
