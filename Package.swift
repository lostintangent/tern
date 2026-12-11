// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Tern",
    platforms: [.macOS("27.0")],
    products: [.executable(name: "tern", targets: ["Tern"])],
    dependencies: [.package(url: "https://github.com/lostintangent/starling", branch: "main")],
    targets: [
        .executableTarget(name: "Tern", dependencies: [
            .product(name: "Starling", package: "starling"),
        ]),
        .testTarget(name: "TernTests", dependencies: [
            "Tern", .product(name: "StarlingTesting", package: "starling"),
        ]),
    ],
    swiftLanguageModes: [.v6]
)
