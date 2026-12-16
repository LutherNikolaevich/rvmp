// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Rvmp",
    platforms: [
        .macOS(.v14)
    ],
    targets: [
        .target(name: "RvmpCore"),
        .executableTarget(
            name: "Rvmp",
            dependencies: ["RvmpCore"]
        ),
        .testTarget(
            name: "RvmpCoreTests",
            dependencies: ["RvmpCore"]
        ),
        .testTarget(
            name: "RvmpTests",
            dependencies: ["Rvmp", "RvmpCore"]
        )
    ]
)
