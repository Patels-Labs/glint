// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Glint",
    platforms: [.macOS("26.0")],
    dependencies: [
        // Self-updating (appcast + EdDSA-signed updates). Pinned; build.sh bundles and signs the framework.
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .executableTarget(name: "Glint", dependencies: [.product(name: "Sparkle", package: "Sparkle")], path: "Sources/Glint")
    ],
    swiftLanguageModes: [.v5]
)
