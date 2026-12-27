// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "BSText",
    platforms: [
        .iOS(.v13)
    ],
    products: [
        .library(
            name: "BSText",
            targets: ["BSText"]
        ),
        .library(
            name: "BSTextSwiftUI",
            targets: ["BSTextSwiftUI"]
        )
    ],
    targets: [
        .target(
            name: "BSText",
            path: "BSText",
            exclude: [
                "BSText.h",
                "SwiftUI",
                "Adapters"
            ],
            resources: [
                .copy("PrivacyInfo.xcprivacy")
            ],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ],
            linkerSettings: [
                .linkedFramework("CoreText"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("UIKit"),
                .linkedFramework("ImageIO"),
                .linkedFramework("Accelerate"),
                .linkedFramework("CoreImage"),
                .linkedFramework("QuartzCore")
            ]
        ),
        .target(
            name: "BSTextSwiftUI",
            dependencies: ["BSText"],
            path: "BSText/SwiftUI",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "BSTextTests",
            dependencies: ["BSText", "BSTextSwiftUI"],
            path: "Tests/BSTextTests",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        )
    ]
)
