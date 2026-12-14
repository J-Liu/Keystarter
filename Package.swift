// swift-tools-version: 5.9

// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright © 2026 Jia Liu

import PackageDescription

let package = Package(
    name: "Keystarter",
    platforms: [.macOS(.v13)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.0")
    ],
    targets: [
        .target(
            name: "SensorReader",
            path: "Sources/SensorReader",
            publicHeadersPath: ".",
            linkerSettings: [
                .linkedFramework("IOKit")
            ]
        ),
        // Shared core for both main app and helper
        .target(
            name: "KeystarterCore",
            path: "Sources/KeystarterCore"
        ),
        // Main application
        .executableTarget(
            name: "Keystarter",
            dependencies: [
                .product(name: "Sparkle", package: "Sparkle"),
                .target(name: "SensorReader"),
                .target(name: "KeystarterCore")
            ],
            path: "Sources/Keystarter",
            resources: [
                .copy("../../Resources/Compiled/Keystarter.icns"),
                .process("../../Resources/MenuBar")
            ]
        ),
        // Helper application (separate process for Note windows)
        .executableTarget(
            name: "KeystarterHelper",
            dependencies: [
                .target(name: "KeystarterCore")
            ],
            path: "Sources/KeystarterHelper",
            resources: [
                .copy("../../Resources/Compiled/Keystarter.icns")
            ]
        )
    ]
)