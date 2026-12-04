// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Cetele",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "Cetele")],
    swiftLanguageModes: [.v5]
)
