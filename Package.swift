// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Cappuccino",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.7", traits: ["TTS"]),
    ],
    targets: [
        .target(name: "CappuccinoCore"),
        .executableTarget(
            name: "Cappuccino",
            dependencies: [
                "CappuccinoCore",
                .product(name: "FluidAudio", package: "FluidAudio"),
            ]
        ),
        .executableTarget(name: "CappuccinoCLI", dependencies: ["CappuccinoCore"]),
        .testTarget(name: "CappuccinoCoreTests", dependencies: ["CappuccinoCore"]),
    ]
)
