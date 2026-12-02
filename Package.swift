// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "VoiceBridge",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "VoiceBridgeCore",
            targets: ["VoiceBridgeCore"]
        ),
        .executable(
            name: "VoiceBridgeApp",
            targets: ["VoiceBridgeApp"]
        )
    ],
    targets: [
        .target(
            name: "VoiceBridgeCore",
            path: "Sources/VoiceBridgeCore"
        ),
        .executableTarget(
            name: "VoiceBridgeApp",
            dependencies: ["VoiceBridgeCore"],
            path: "Sources/VoiceBridgeApp"
        ),
        .testTarget(
            name: "VoiceBridgeCoreTests",
            dependencies: ["VoiceBridgeCore"],
            path: "Tests/VoiceBridgeCoreTests"
        )
    ]
)
