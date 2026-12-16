// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Rvmp",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "rvmp", targets: ["rvmp"])
    ],
    targets: [
        .target(name: "RvmpCore"),
        .executableTarget(
            name: "rvmp",
            dependencies: ["RvmpCore"],
            path: "Sources/rvmp"
        ),
        .testTarget(
            name: "RvmpCoreTests",
            dependencies: ["RvmpCore"]
        )
    ]
)
