// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WakeBar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "WakeBar"),
        .testTarget(name: "WakeBarTests", dependencies: ["WakeBar"]),
    ]
)
