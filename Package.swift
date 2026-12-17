// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WakeBar",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "PowerIPC"),
        .executableTarget(name: "PowerService", dependencies: ["PowerIPC"]),
        .executableTarget(name: "WakeBar", dependencies: ["PowerIPC"]),
        .testTarget(name: "WakeBarTests", dependencies: ["WakeBar", "PowerIPC"]),
    ]
)
