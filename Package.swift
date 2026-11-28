// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Owl",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Owl", path: "Sources/Owl")
    ]
)
