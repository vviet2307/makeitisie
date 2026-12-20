// swift-tools-version: 6.0
import PackageDescription

/// Platform-independent domain logic for Makeitisie.
///
/// Everything in here is pure Swift + Foundation (no SwiftUI, SwiftData or
/// ActivityKit), so it can be unit-tested quickly with `swift test` on macOS
/// or Linux, without a simulator.
let package = Package(
    name: "MakeitisieCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "MakeitisieCore", targets: ["MakeitisieCore"]),
    ],
    targets: [
        .target(name: "MakeitisieCore"),
        .testTarget(
            name: "MakeitisieCoreTests",
            dependencies: ["MakeitisieCore"]
        ),
    ]
)
