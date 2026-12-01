// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "BOESAudioBar",
    defaultLocalization: "en",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "BOESAudioBar", targets: ["BOESAudioBar"])],
    targets: [
        .target(
            name: "LGDDC",
            linkerSettings: [.linkedFramework("CoreGraphics"), .linkedFramework("IOKit")]
        ),
        .executableTarget(name: "BOESAudioBar", dependencies: ["LGDDC"], resources: [.process("Resources")]),
        .testTarget(name: "BOESAudioBarTests", dependencies: ["BOESAudioBar"])
    ]
)
