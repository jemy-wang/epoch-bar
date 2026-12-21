// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TimestampBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "TimestampCore", targets: ["TimestampCore"]),
        .executable(name: "TimestampBar", targets: ["TimestampBar"])
    ],
    targets: [
        .target(
            name: "TimestampCore",
            path: "Sources/TimestampCore"
        ),
        .executableTarget(
            name: "TimestampBar",
            dependencies: ["TimestampCore"],
            path: "Sources/TimestampBar",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon")
            ]
        ),
        .executableTarget(
            name: "TimestampCoreTests",
            dependencies: ["TimestampCore"],
            path: "Tests/TimestampCoreTests"
        )
    ]
)
