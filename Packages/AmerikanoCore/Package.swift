// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AmerikanoCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "AmerikanoCore", targets: ["AmerikanoCore"])],
    targets: [
        .target(name: "AmerikanoCore"),
        .testTarget(name: "AmerikanoCoreTests", dependencies: ["AmerikanoCore"]),
    ]
)
