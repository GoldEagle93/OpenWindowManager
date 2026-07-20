// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OpenWindowManager",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "OpenWindowManager", targets: ["OpenWindowManager"]),
        .library(name: "OpenWindowManagerLib", targets: ["OpenWindowManagerLib"])
    ],
    targets: [
        .target(
            name: "OpenWindowManagerLib",
            path: "Sources/OpenWindowManagerLib",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .executableTarget(
            name: "OpenWindowManager",
            dependencies: ["OpenWindowManagerLib"],
            path: "Sources/OpenWindowManager"
        ),
        .testTarget(
            name: "OpenWindowManagerTests",
            dependencies: ["OpenWindowManagerLib"],
            path: "Tests/OpenWindowManagerTests"
        )
    ]
)
