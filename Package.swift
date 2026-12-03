// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "swift-url",
    platforms: [
        .macOS(.v13),
        .iOS(.v16),
        .tvOS(.v16),
        .watchOS(.v9),
    ],
    products: [
        .library(name: "WHATWGURL", targets: ["WHATWGURL"]),
    ],
    targets: [
        .target(
            name: "WHATWGURL",
            path: "Sources/WHATWGURL"
        ),
        .testTarget(
            name: "Conformance",
            dependencies: ["WHATWGURL"],
            path: "Tests/Conformance",
            resources: [.copy("wpt"), .copy("unicode"), .copy("expected-failures.txt")]
        ),
        .testTarget(
            name: "WHATWGURLTests",
            dependencies: ["WHATWGURL"],
            path: "Tests/WHATWGURLTests"
        ),
    ]
)
