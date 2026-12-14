// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "UpdateScout",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "ScoutCore", targets: ["ScoutCore"]),
        .executable(name: "updatescout-cli", targets: ["ScoutCLI"]),
        .executable(name: "UpdateScout", targets: ["UpdateScout"])
    ],
    targets: [
        .target(name: "ScoutCore"),
        .executableTarget(name: "ScoutCLI", dependencies: ["ScoutCore"]),
        .executableTarget(
            name: "UpdateScout",
            dependencies: ["ScoutCore"],
            path: "Sources/UpdateScout"
        ),
        .testTarget(
            name: "UpdateScoutTests",
            dependencies: ["UpdateScout", "ScoutCore"],
            path: "Tests/UpdateScoutTests",
            resources: [.process("Fixtures")]
        )
    ],
    swiftLanguageModes: [.v6]
)
