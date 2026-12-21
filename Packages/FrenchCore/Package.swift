// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "FrenchCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "FrenchCore", targets: ["FrenchCore"])],
    targets: [
        .target(name: "FrenchCore"),
        .testTarget(name: "FrenchCoreTests", dependencies: ["FrenchCore"]),
    ]
)
