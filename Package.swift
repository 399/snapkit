// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SnapKit",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "SnapKit", targets: ["SnapKit"])
    ],
    targets: [
        .executableTarget(
            name: "SnapKit",
            path: "SnapKit",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreText"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        )
    ]
)
