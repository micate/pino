// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "Pino", platforms: [.macOS(.v14)], dependencies: [
    .package(url: "https://github.com/sparkle-project/Sparkle.git", exact: "2.11.0")
], targets: [
    .executableTarget(name: "Pino", dependencies: ["Sparkle"], linkerSettings: [
        .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
    ]),
    .testTarget(name: "PinoTests", dependencies: ["Pino"])
])
