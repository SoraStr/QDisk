// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "QDisk",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "SMARTCore"
        ),
        .testTarget(
            name: "SMARTCoreTests",
            dependencies: ["SMARTCore"]
        ),
        .executableTarget(
            name: "QDiskApp",
            dependencies: ["SMARTCore"]
        ),
        .testTarget(
            name: "QDiskAppTests",
            dependencies: ["QDiskApp"]
        ),
        .executableTarget(
            name: "SMARTDiag",
            dependencies: ["SMARTCore"]
        ),
    ]
)
