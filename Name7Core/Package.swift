// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Name7Core",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "Name7Core", targets: ["Name7Core"]),
    ],
    targets: [
        .target(name: "Name7Core"),
        .testTarget(name: "Name7CoreTests", dependencies: ["Name7Core"]),
    ],
    swiftLanguageModes: [.v6]
)
