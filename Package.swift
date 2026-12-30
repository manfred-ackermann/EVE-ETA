// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "EVEETA",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "EVEETA", targets: ["EVEETA"])
    ],
    targets: [
        .target(name: "ETACore"),
        .executableTarget(name: "EVEETA", dependencies: ["ETACore"]),
        .testTarget(name: "ETACoreTests", dependencies: ["ETACore"])
    ]
)
