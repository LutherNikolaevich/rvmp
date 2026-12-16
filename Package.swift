// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Rvmp",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "rvmp", targets: ["rvmp"]),
        .executable(name: "RvmpApp", targets: ["RvmpApp"])
    ],
    targets: [
        .target(name: "RvmpCore"),
        .executableTarget(
            name: "RvmpApp",
            dependencies: ["RvmpCore"],
            path: "Sources/Rvmp"
        ),
        .executableTarget(
            name: "rvmp",
            dependencies: ["RvmpCore"],
            path: "Sources/RvmpCLI"
        ),
        .testTarget(
            name: "RvmpCoreTests",
            dependencies: ["RvmpCore"]
        ),
        .testTarget(
            name: "RvmpTests",
            dependencies: ["RvmpApp", "RvmpCore"]
        )
    ]
)
