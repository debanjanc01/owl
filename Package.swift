// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ProcBar",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "ProcBar", path: "Sources/ProcBar")
    ]
)
