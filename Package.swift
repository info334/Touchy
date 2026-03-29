// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "Touchy",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "Touchy",
            path: "Sources",
            exclude: ["Touchy.entitlements"]
        ),
        .executableTarget(
            name: "TouchyTests",
            path: "Tests"
        )
    ]
)
