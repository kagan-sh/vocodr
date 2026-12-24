// swift-tools-version: 6.2
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "Vocodr",
    platforms: [.macOS(.v26)],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.7", traits: ["TTS"]),
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.1"),
    ],
    targets: [
        .target(name: "VocodrCore", swiftSettings: strict),
        .executableTarget(
            name: "Vocodr",
            dependencies: [
                "VocodrCore",
                .product(name: "FluidAudio", package: "FluidAudio"),
                .product(name: "Sparkle", package: "Sparkle"),
            ],
            swiftSettings: strict
        ),
        .executableTarget(name: "VocodrCLI", dependencies: ["VocodrCore"], swiftSettings: strict),
        .testTarget(name: "VocodrCoreTests", dependencies: ["VocodrCore"], swiftSettings: strict),
        .testTarget(name: "VocodrCLITests", dependencies: ["VocodrCLI", "VocodrCore"], swiftSettings: strict),
        .testTarget(
            name: "VocodrIntegrationTests",
            dependencies: ["Vocodr", "VocodrCLI", "VocodrCore"],
            resources: [.copy("Fixtures")],
            swiftSettings: strict
        ),
    ]
)
