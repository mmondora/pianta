// swift-tools-version: 6.0
import PackageDescription

let package = Package(name: "diorama", platforms: [.macOS("26.0")], dependencies: [.package(path: "../../PiantaCore")],
    targets: [.executableTarget(name: "diorama", dependencies: ["PiantaCore"])])
