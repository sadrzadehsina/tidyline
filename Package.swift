// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tidyline",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/weichsel/ZIPFoundation.git", from: "0.9.21")
    ],
    targets: [
        .target(name: "ReadingBridge"),
        .executableTarget(name: "TidylineHost", dependencies: ["ReadingBridge"]),
        .executableTarget(name: "Tidyline", dependencies: ["ReadingBridge", "ZIPFoundation"]),
        .testTarget(name: "TidylineTests", dependencies: ["Tidyline", "ReadingBridge", "ZIPFoundation"])
    ]
)
