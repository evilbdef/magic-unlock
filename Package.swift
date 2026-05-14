// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MagicUnlock",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MagicUnlock", targets: ["MagicUnlock"])
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "MagicUnlock",
            dependencies: [],
            path: "Sources/MagicUnlock"
        )
    ]
)
