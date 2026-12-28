// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PiantaCore",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [.library(name: "PiantaCore", targets: ["PiantaCore"])],
    targets: [
        .target(name: "PiantaCore"),
        .testTarget(name: "PiantaCoreTests", dependencies: ["PiantaCore"]),
    ]
)
