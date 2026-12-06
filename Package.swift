// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SkillsHub",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "SkillsHubCore", targets: ["SkillsHubCore"]),
        .executable(name: "SkillsHub", targets: ["SkillsHub"])
    ],
    targets: [
        .target(
            name: "SkillsHubCore",
            path: "Sources/SkillsHubCore"
        ),
        .executableTarget(
            name: "SkillsHub",
            dependencies: ["SkillsHubCore"],
            path: "Sources/SkillsHub"
        ),
        .executableTarget(
            name: "SkillsHubSelfTest",
            dependencies: ["SkillsHubCore"],
            path: "Sources/SkillsHubSelfTest"
        )
    ]
)
