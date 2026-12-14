// swift-tools-version: 6.2
import PackageDescription
import Foundation

// A checksum-verified local binary allows offline builds after the initial fetch.
let localSparkle = ".build/verified-sparkle/Sparkle.xcframework"
let offline = FileManager.default.fileExists(atPath: localSparkle)
let sparkle: Target = offline ? .binaryTarget(name: "Sparkle", path: localSparkle) : .binaryTarget(
    name: "Sparkle",
    url: "https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/Sparkle-for-Swift-Package-Manager.zip",
    checksum: "f5328479d1cc4474e22ee872b4bba05f1db736490aedf9edfa50cf07f98a6c15"
)

let package = Package(
    name: "UpdateScout",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "ScoutCore", targets: ["ScoutCore"]),
        .executable(name: "updatescout-cli", targets: ["ScoutCLI"]),
        .executable(name: "UpdateScout", targets: ["UpdateScout"])
    ],
    targets: [
        sparkle,
        .target(name: "ScoutCore"),
        .executableTarget(name: "ScoutCLI", dependencies: ["ScoutCore"]),
        .executableTarget(
            name: "UpdateScout",
            dependencies: ["ScoutCore", "Sparkle"],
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
