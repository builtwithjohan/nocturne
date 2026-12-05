// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Nocturne",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure logic: lyrics models, LRC parsing, word timing, LRCLIB client.
        // Kept free of AppKit so it is importable and unit-testable.
        .target(
            name: "NocturneCore",
            path: "Sources/NocturneCore",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // The app itself: menu bar, overlay window, now-playing reader.
        .executableTarget(
            name: "Nocturne",
            dependencies: ["NocturneCore"],
            path: "Sources/Nocturne",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // XCTest is unavailable without full Xcode, so tests run as a plain
        // executable with hand-rolled assertions: `swift run NocturneCoreTests`.
        .executableTarget(
            name: "NocturneCoreTests",
            dependencies: ["NocturneCore"],
            path: "Tests/NocturneCoreTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
