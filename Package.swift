// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Claudios",
    platforms: [.macOS(.v13)],
    products: [
        // The app is called Claudios; the module keeps the mascot's name.
        .executable(name: "Claudios", targets: ["Clawd"])
    ],
    targets: [
        .executableTarget(
            name: "Clawd",
            path: "Sources/Clawd",
            swiftSettings: [
                .unsafeFlags(["-F", "/System/Library/PrivateFrameworks"])
            ],
            linkerSettings: [
                .linkedFramework("DFRFoundation"),
                .unsafeFlags(["-F", "/System/Library/PrivateFrameworks"]),
            ]
        ),
        .testTarget(
            name: "ClawdTests",
            dependencies: ["Clawd"],
            path: "Tests/ClawdTests"
        ),
    ]
)
