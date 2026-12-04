import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct SwiftPMCoverageTests {
    @Test func exportSwiftPMCoverageThrowsNoProfileWhenPackageHasNotRunWithCoverage() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-swiftpm-cov-\(UUID().uuidString)")
        let sourcesDir = tempRoot.appendingPathComponent("Sources/Sample")
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let manifest = """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(
                name: "Sample",
                targets: [.target(name: "Sample")]
            )
            """
        try Data(manifest.utf8).write(to: tempRoot.appendingPathComponent("Package.swift"))
        try Data("public func hello() {}\n".utf8)
            .write(to: sourcesDir.appendingPathComponent("Sample.swift"))

        #expect(throws: SwiftPMExportError.self) {
            try exportSwiftPMCoverage(packagePath: tempRoot.path, note: { _ in })
        }
    }

}
