// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Tatami",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(name: "Tatami", targets: ["Tatami"]),
    ],
    targets: [
        .target(name: "Tatami"),
        .testTarget(name: "TatamiTests", dependencies: ["Tatami"]),
    ]
)
