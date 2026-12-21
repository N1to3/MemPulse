// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MemPulse",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "MemPulseCore", targets: ["MemPulseCore"]),
        .executable(name: "MemPulse", targets: ["MemPulse"])
    ],
    targets: [
        .target(
            name: "MemPulseCore",
            path: "Sources/MemPulseCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("UserNotifications"),
                .linkedFramework("Carbon")
            ]
        ),
        .executableTarget(
            name: "MemPulse",
            dependencies: ["MemPulseCore"],
            path: "Sources/MemPulse"
        ),
        .testTarget(
            name: "MemPulseTests",
            dependencies: ["MemPulseCore"],
            path: "Tests/MemPulseTests"
        )
    ]
)
