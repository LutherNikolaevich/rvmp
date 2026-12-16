// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Rvmp",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .target(name: "RvmpCore"),
        .target(name: "AutoClickerCore"),
        .executableTarget(
            name: "Rvmp",
            dependencies: ["RvmpCore", "AutoClickerCore"]
        ),
        .testTarget(
            name: "RvmpCoreTests",
            dependencies: ["RvmpCore"]
        ),
        .testTarget(
            name: "AutoClickerCoreTests",
            dependencies: ["AutoClickerCore"]
        ),
        .testTarget(
            name: "RvmpTests",
            dependencies: ["Rvmp", "RvmpCore", "AutoClickerCore"]
        )
    ]
)
