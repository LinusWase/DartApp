// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "DartsCore",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(name: "DartsCore", targets: ["DartsCore"]),
    ],
    targets: [
        .target(name: "DartsCore"),
        .testTarget(name: "DartsCoreTests", dependencies: ["DartsCore"]),
    ]
)
