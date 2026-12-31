// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Claudios",
    platforms: [.macOS(.v13)],
    products: [
        // The app is called Claudios; the module keeps the mascot's name.
        .executable(name: "Claudios", targets: ["Clawd"])
    ],
    dependencies: [
        // In-app updates. See docs/auto-updates.md.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.8.0"),
    ],
    targets: [
        .executableTarget(
            name: "Clawd",
            dependencies: [.product(name: "Sparkle", package: "Sparkle")],
            path: "Sources/Clawd",
            swiftSettings: [
                .unsafeFlags(["-F", "/System/Library/PrivateFrameworks"])
            ],
            linkerSettings: [
                .linkedFramework("DFRFoundation"),
                .unsafeFlags(["-F", "/System/Library/PrivateFrameworks"]),
                // Where `make bundle` puts Sparkle.framework.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"]),
            ]
        ),
        .testTarget(
            name: "ClawdTests",
            dependencies: ["Clawd"],
            path: "Tests/ClawdTests"
        ),
    ]
)
