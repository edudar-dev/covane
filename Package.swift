// swift-tools-version: 6.0
// Covane: turns `llvm-cov export` JSON into a static HTML coverage site and a Markdown
// summary. The library holds the logic; the `covane` command only reads and writes files.

import PackageDescription

let package = Package(
    name: "Covane",
    platforms: [.macOS(.v12)],
    targets: [
        .target(name: "CovaneCore"),
        .executableTarget(name: "covane", dependencies: ["CovaneCore"]),
        .testTarget(
            name: "CovaneCoreTests",
            dependencies: ["CovaneCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
