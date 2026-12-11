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
            .product(name: "StarlingSyntax", package: "starling"),
        ], linkerSettings: [.unsafeFlags([
            // Keep the verified release installer in the single executable that runs it.
            "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__install_sh",
            "-Xlinker", "\(Context.packageDirectory)/scripts/install.sh",
        ])]),
        .testTarget(name: "TernTests", dependencies: [
            "Tern", .product(name: "StarlingTesting", package: "starling"),
        ]),
    ],
    swiftLanguageModes: [.v6]
)
