// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Glint",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: lyrics models, LRC parsing, word timing, LRCLIB client.
        // Kept free of AppKit so it is importable and unit-testable.
        .target(
            name: "GlintCore",
            path: "Sources/GlintCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // The app itself: menu bar, overlay window, now-playing reader.
        .executableTarget(
            name: "Glint",
            dependencies: ["GlintCore"],
            path: "Sources/Glint",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // XCTest is unavailable without full Xcode, so tests run as a plain
        // executable with hand-rolled assertions: `swift run GlintCoreTests`.
        .executableTarget(
            name: "GlintCoreTests",
            dependencies: ["GlintCore"],
            path: "Tests/GlintCoreTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
