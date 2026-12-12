// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "swift-unicode-bidi",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9),
    ],
    products: [
        .library(name: "UnicodeBidi", targets: ["UnicodeBidi"]),
    ],
    targets: [
        .target(
            name: "UnicodeBidi",
            path: "Sources/UnicodeBidi"
        ),
        .testTarget(
            name: "UnicodeBidiTests",
            dependencies: ["UnicodeBidi"],
            path: "Tests/UnicodeBidiTests"
        ),
        .testTarget(
            name: "Conformance",
            dependencies: ["UnicodeBidi"],
            path: "Tests/Conformance",
            resources: [.copy("wpt"), .copy("expected-failures.txt"), .copy("SOURCE.md")]
        ),
    ]
)