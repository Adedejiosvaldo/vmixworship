// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "AetherCast",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "AetherCast",
            targets: ["AetherCast"]
        )
    ],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "AetherCast",
            dependencies: [],
            path: "Sources/AetherCast",
            resources: [
                .copy("Resources/bible.sqlite")
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "AetherCastTests",
            dependencies: ["AetherCast"],
            path: "Tests/AetherCastTests"
        ),
    ]
)
