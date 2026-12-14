// swift-tools-version: 6.2
import PackageDescription

var products: [Product] = [
    .library(name: "OneShotUI", targets: ["OneShotUI"]),
    .library(name: "OneShotUIUIKit", targets: ["OneShotUIUIKit"]),
]
var targets: [Target] = [
    .target(name: "OneShotUI", resources: [.process("Resources")]),
    .target(name: "OneShotUIUIKit", dependencies: ["OneShotUI"]),
    .testTarget(name: "OneShotUITests", dependencies: ["OneShotUI"]),
]
#if os(macOS)
    products += [
        .library(name: "OneShotUIAppKit", targets: ["OneShotUIAppKit"]),
        .library(name: "OneShotUIMetal", targets: ["OneShotUIMetal"]),
        .executable(name: "OneShotUIEditingCheck", targets: ["OneShotUIEditingCheck"]),
    ]
    targets += [
        .target(name: "OneShotUIAppKit", dependencies: ["OneShotUI", "OneShotUIMetal"]),
        .target(name: "OneShotUIMetal", dependencies: ["OneShotUI"]),
        .testTarget(name: "OneShotUIMetalTests", dependencies: ["OneShotUIMetal"]),
        .testTarget(name: "OneShotUIAppKitTests", dependencies: ["OneShotUI", "OneShotUIAppKit"]),
        .executableTarget(
            name: "OneShotUIEditingCheck", dependencies: ["OneShotUI", "OneShotUIAppKit"], path: "Examples/EditingCheck"
        ),
    ]
#endif

let package = Package(
    name: "OneShotUI", defaultLocalization: "en", platforms: [.macOS(.v14), .iOS(.v17)], products: products,
    targets: targets)
