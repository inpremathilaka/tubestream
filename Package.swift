// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "TubeStream",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "TubeStream", targets: ["TubeStream"]),
        .library(name: "TubeStreamCore", targets: ["TubeStreamCore"]),
        .library(name: "TubeStreamWebScript", targets: ["TubeStreamWebScript"])
    ],
    targets: [
        .target(
            name: "TubeStreamWebScript",
            path: "shared",
            sources: ["TubeStreamWebScript.swift"],
            resources: [.copy("web-inject.js")]
        ),
        .target(
            name: "TubeStreamCore",
            dependencies: ["TubeStreamWebScript"],
            path: "macos/Sources/TubeStreamCore"
        ),
        .executableTarget(
            name: "TubeStream",
            dependencies: ["TubeStreamCore", "TubeStreamWebScript"],
            path: "macos/Sources/TubeStream",
            linkerSettings: [
                .linkedFramework("Cocoa"),
                .linkedFramework("WebKit"),
                .linkedFramework("MediaPlayer"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "TubeStreamCoreTests",
            dependencies: ["TubeStreamCore", "TubeStreamWebScript"],
            path: "macos/Tests/TubeStreamCoreTests"
        )
    ]
)
