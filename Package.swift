// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "Pino", platforms: [.macOS(.v14)], targets: [
    .executableTarget(name: "Pino"),
    .testTarget(name: "PinoTests", dependencies: ["Pino"])
])
