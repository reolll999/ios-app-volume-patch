// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SoundMixCore",
    platforms: [
        .iOS(.v16),
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "SoundMixCore",
            targets: ["SoundMixCore"]
        )
    ],
    targets: [
        .target(
            name: "SoundMixCore"
        ),
        .testTarget(
            name: "SoundMixCoreTests",
            dependencies: ["SoundMixCore"]
        )
    ]
)
