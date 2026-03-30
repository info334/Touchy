// swift-tools-version:5.7
// This Package.swift is for CLI build verification only.
// The canonical build system is the Xcode project (TouchClaude.xcodeproj).
import PackageDescription

let package = Package(
    name: "Touchy",
    platforms: [.macOS(.v13)],
    dependencies: [
    ],
    targets: [
        .target(
            name: "TouchyCore",
            dependencies: [],
            path: "Sources/Core"
        ),
        .executableTarget(
            name: "Touchy",
            dependencies: ["TouchyCore"],
            path: "Sources/App",
            exclude: ["Touchy.entitlements"]
        ),
        // Uses executableTarget for Command Line Tools environments (no XCTest).
        // With Xcode installed, change to .testTarget to enable `swift test`.
        // The test file auto-selects XCTest vs fallback harness via #if canImport(XCTest).
        .executableTarget(
            name: "TouchyTests",
            dependencies: ["TouchyCore"],
            path: "Tests"
        )
    ]
)
