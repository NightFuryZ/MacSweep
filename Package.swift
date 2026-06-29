// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "MacSweep",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "MacSweepCore", targets: ["MacSweepCore"]),
        .library(name: "MacSweepPlatform", targets: ["MacSweepPlatform"]),
        .library(name: "MacSweepUI", targets: ["MacSweepUI"]),
        .executable(name: "MacSweep", targets: ["MacSweepApp"])
    ],
    targets: [
        .target(name: "MacSweepCore"),
        .target(name: "MacSweepPlatform", dependencies: ["MacSweepCore"]),
        .target(name: "MacSweepUI", dependencies: ["MacSweepCore", "MacSweepPlatform"]),
        .executableTarget(name: "MacSweepApp", dependencies: ["MacSweepCore", "MacSweepPlatform", "MacSweepUI"]),
        .testTarget(name: "MacSweepCoreTests", dependencies: ["MacSweepCore"]),
        .testTarget(name: "MacSweepPlatformTests", dependencies: ["MacSweepPlatform", "MacSweepCore"]),
        .testTarget(name: "MacSweepUITests", dependencies: ["MacSweepUI", "MacSweepCore"])
    ]
)
