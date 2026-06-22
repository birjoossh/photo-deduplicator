// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DedupEngine",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "DedupEngine", targets: ["DedupEngine"])
    ],
    targets: [
        .target(name: "DedupEngine"),
        .testTarget(name: "DedupEngineTests", dependencies: ["DedupEngine"])
    ]
)
