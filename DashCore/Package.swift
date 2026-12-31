// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "DashCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "DashCore", targets: ["DashCore"])],
    targets: [
        .target(name: "DashCore"),
        .testTarget(name: "DashCoreTests", dependencies: ["DashCore"]),
    ]
)
