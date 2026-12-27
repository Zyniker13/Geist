// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "swift-jpeg",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9),
    ],
    products: [
        .library(name: "JPEG", targets: ["JPEG"]),
    ],
    targets: [
        .target(
            name: "JPEG",
            path: "Sources/JPEG"
        ),
        .testTarget(
            name: "JPEGTests",
            dependencies: ["JPEG"],
            path: "Tests/JPEGTests"
        ),
        .testTarget(
            name: "Conformance",
            dependencies: ["JPEG"],
            path: "Tests/Conformance",
            resources: [
                .copy("testimages"),
                .copy("fixtures"),
                .copy("expected-failures.txt"),
                .copy("bad-files.json"),
                .copy("SOURCE.md"),
            ]
        ),
    ]
)