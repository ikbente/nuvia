// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "NuviaCore",
    platforms: [.iOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "NuviaCore", targets: ["NuviaCore"])
    ],
    targets: [
        .target(name: "NuviaCore"),
        .testTarget(name: "NuviaCoreTests", dependencies: ["NuviaCore"]),
    ]
)
