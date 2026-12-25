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
    dependencies: [
        // RTMP/SRT live streaming (H.264/AAC transport to YouTube, Facebook, Twitch, custom servers)
        .package(url: "https://github.com/HaishinKit/HaishinKit.swift", exact: "2.2.5")
    ],
    targets: [
        .executableTarget(
            name: "AetherCast",
            dependencies: [
                .product(name: "HaishinKit", package: "HaishinKit.swift"),
                .product(name: "RTMPHaishinKit", package: "HaishinKit.swift"),
                .product(name: "SRTHaishinKit", package: "HaishinKit.swift")
            ],
            path: "Sources/AetherCast",
            resources: [
                .copy("Resources/bible.sqlite"),
                .copy("Resources/remote.html")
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
