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
        .library(name: "TatamiDemo", targets: ["TatamiDemo"]),
    ],
    targets: [
        .target(name: "Tatami"),
        .target(name: "TatamiDemo", dependencies: ["Tatami"]),
        .testTarget(name: "TatamiTests", dependencies: ["Tatami"]),
    ]
)
