// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CalimoCore",
    platforms: [.macOS("27.0"), .iOS("26.0")],
    targets: [
        .target(name: "CalimoCore", path: "Core"),
        .testTarget(name: "CalimoCoreTests", dependencies: ["CalimoCore"], path: "CoreTests")
    ]
)
