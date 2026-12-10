// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StrilloCore",
    platforms: [.macOS(.v15)],
    products: [.library(name: "StrilloCore", targets: ["StrilloCore"])],
    targets: [
        .target(name: "StrilloCore"),
        .testTarget(name: "StrilloCoreTests", dependencies: ["StrilloCore"]),
    ]
)
