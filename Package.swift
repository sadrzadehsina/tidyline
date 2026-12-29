// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Tidyline",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Tidyline"),
        .testTarget(name: "TidylineTests", dependencies: ["Tidyline"])
    ]
)
