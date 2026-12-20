// swift-tools-version: 5.8
import PackageDescription

let package = Package(
    name: "CodexConfigSwitcher",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "CodexConfigSwitcher", targets: ["CodexConfigSwitcher"])
    ],
    targets: [
        .executableTarget(name: "CodexConfigSwitcher"),
        .testTarget(name: "CodexConfigSwitcherTests", dependencies: ["CodexConfigSwitcher"])
    ]
)
