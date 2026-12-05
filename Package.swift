// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BMCore",
    platforms: [.iOS(.v16), .macOS(.v12)],
    products: [.library(name: "BMCore", targets: ["BMCore"])],
    targets: [
        .target(name: "BMCore", resources: [.process("Resources")]),
        .testTarget(name: "BMCoreTests", dependencies: ["BMCore"])
    ]
)
