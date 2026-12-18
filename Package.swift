// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Vocodr",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.7", traits: ["TTS"]),
    ],
    targets: [
        .target(name: "VocodrCore"),
        .executableTarget(
            name: "Vocodr",
            dependencies: [
                "VocodrCore",
                .product(name: "FluidAudio", package: "FluidAudio"),
            ]
        ),
        .executableTarget(name: "VocodrCLI", dependencies: ["VocodrCore"]),
        .testTarget(name: "VocodrCoreTests", dependencies: ["VocodrCore"]),
        .testTarget(name: "VocodrCLITests", dependencies: ["VocodrCLI", "VocodrCore"]),
    ]
)
