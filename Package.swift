// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ToolboxCore",
    platforms: [.iOS("27.0")],
    products: [.library(name: "ToolboxCore", targets: ["ToolboxCore"])],
    targets: [
        .target(name: "ToolboxCore"),
        .testTarget(name: "ToolboxCoreTests", dependencies: ["ToolboxCore"])
    ]
)
