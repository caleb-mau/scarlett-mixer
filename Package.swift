// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScarlettMixer",
    platforms: [.macOS(.v15)],
    products: [.executable(name: "ScarlettMixer", targets: ["ScarlettMixer"])],
    targets: [
        .target(name: "AudioRouterCore", swiftSettings: [.swiftLanguageMode(.v5)]),
        .executableTarget(name: "ScarlettMixer",
                          dependencies: ["AudioRouterCore"],
                          swiftSettings: [.swiftLanguageMode(.v5)])
    ]
)
