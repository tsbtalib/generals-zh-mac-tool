// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "GZHTool",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "GZHTool", path: "Sources/GZHTool")
    ]
)
