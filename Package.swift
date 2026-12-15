// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "CmdVZen",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/thezensuite/zen-kit.git", exact: "0.2.0")
    ],
    targets: [
        .target(name: "History", path: "Sources/Core"),
        .executableTarget(
            name: "App",
            dependencies: [
                "History",
                .product(name: "ZenCompatibility", package: "zen-kit"),
                .product(name: "ZenSystem", package: "zen-kit"),
                .product(name: "ZenUI", package: "zen-kit")
            ],
            path: "Sources", exclude: ["Core"], sources: ["App", "Features", "Platform"],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "HistoryTests", dependencies: ["History", "App"], path: "Tests/CoreTests"),
        .testTarget(name: "SettingsTests", dependencies: [
            "App",
            .product(name: "ZenCompatibility", package: "zen-kit"),
            .product(name: "ZenSnapshots", package: "zen-kit"),
            .product(name: "ZenSystem", package: "zen-kit"),
            .product(name: "ZenUI", package: "zen-kit")
        ])
    ]
)
