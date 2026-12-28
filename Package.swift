// swift-tools-version: 6.0
import PackageDescription

let swift6Settings: [SwiftSetting] = [
    .swiftLanguageMode(.v6)
]

let package = Package(
    name: "BSText",
    platforms: [
        .iOS(.v16)
    ],
    products: [
        .library(
            name: "BSTextCore",
            targets: ["BSTextCore"]
        ),
        .library(
            name: "BSTextRender",
            targets: ["BSTextRender"]
        ),
        .library(
            name: "BSTextEditor",
            targets: ["BSTextEditor"]
        ),
        .library(
            name: "BSTextSwiftUI",
            targets: ["BSTextSwiftUI"]
        ),
        .library(
            name: "BSTextYYImage",
            targets: ["BSTextYYImage"]
        ),
        .library(
            name: "BSTextCompat",
            targets: ["BSTextCompat"]
        ),
        .library(
            name: "BSText",
            targets: ["BSText"]
        )
    ],
    targets: [
        .target(
            name: "BSTextCore",
            path: "Sources/BSTextCore",
            resources: [
                .copy("PrivacyInfo.xcprivacy")
            ],
            swiftSettings: swift6Settings,
            linkerSettings: [
                .linkedFramework("CoreText"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .target(
            name: "BSTextRender",
            dependencies: ["BSTextCore"],
            path: "Sources/BSTextRender",
            swiftSettings: swift6Settings,
            linkerSettings: [
                .linkedFramework("UIKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ImageIO")
            ]
        ),
        .target(
            name: "BSTextEditor",
            dependencies: ["BSTextCore", "BSTextRender"],
            path: "Sources/BSTextEditor",
            swiftSettings: swift6Settings,
            linkerSettings: [
                .linkedFramework("UIKit"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .target(
            name: "BSTextSwiftUI",
            dependencies: ["BSTextCore", "BSTextRender", "BSTextEditor"],
            path: "Sources/BSTextSwiftUI",
            swiftSettings: swift6Settings,
            linkerSettings: [
                .linkedFramework("SwiftUI")
            ]
        ),
        .target(
            name: "BSTextYYImage",
            dependencies: ["BSTextRender"],
            path: "Sources/BSTextYYImage",
            swiftSettings: swift6Settings
        ),
        .target(
            name: "BSTextCompat",
            dependencies: ["BSTextCore", "BSTextRender", "BSTextEditor"],
            path: "Sources/BSTextCompat",
            exclude: [
                "include"
            ],
            swiftSettings: swift6Settings
        ),
        .target(
            name: "BSText",
            dependencies: ["BSTextCore", "BSTextRender", "BSTextEditor", "BSTextCompat"],
            path: "Sources/BSTextUmbrella",
            swiftSettings: swift6Settings
        ),
        .testTarget(
            name: "BSTextCoreTests",
            dependencies: ["BSTextCore"],
            path: "Tests/BSTextCoreTests",
            swiftSettings: swift6Settings
        ),
        .testTarget(
            name: "BSTextRenderOnlyTests",
            dependencies: ["BSTextCore", "BSTextRender"],
            path: "Tests/BSTextRenderOnlyTests",
            swiftSettings: swift6Settings
        ),
        .testTarget(
            name: "BSTextUITests",
            dependencies: ["BSTextCore", "BSTextRender", "BSTextEditor", "BSTextSwiftUI", "BSTextCompat", "BSText"],
            path: "Tests/BSTextUITests",
            exclude: [
                "PerformanceBaselineThresholds.json",
                "BSText.xcbaseline"
            ],
            swiftSettings: swift6Settings
        ),
        .testTarget(
            name: "BSTextSnapshotTests",
            dependencies: ["BSTextCore", "BSTextRender", "BSTextCompat"],
            path: "Tests/BSTextSnapshotTests",
            exclude: [
                "__Snapshots__"
            ],
            swiftSettings: swift6Settings
        )
    ]
)
