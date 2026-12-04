// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "HaftalikPlan",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "HaftalikPlan")],
    swiftLanguageModes: [.v5]
)
