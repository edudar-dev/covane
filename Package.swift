// swift-tools-version: 6.0
// Covane: turns `llvm-cov export` JSON into a static HTML coverage site and a Markdown
// summary. The library holds the logic; the `covane` command only reads and writes files.

import PackageDescription

let package = Package(
    name: "Covane",
    platforms: [.macOS(.v12)],
    targets: [
        .target(
            name: "CovaneCore",
            exclude: ["Web"],
            plugins: [.plugin(name: "EmbedWebAssetsPlugin")]
        ),
        .executableTarget(name: "covane", dependencies: ["CovaneCore"]),
        .executableTarget(name: "EmbedWebAssets"),
        .plugin(
            name: "EmbedWebAssetsPlugin",
            capability: .buildTool(),
            dependencies: ["EmbedWebAssets"]
        ),
        .testTarget(
            name: "CovaneCoreTests",
            dependencies: ["CovaneCore", "covane"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
