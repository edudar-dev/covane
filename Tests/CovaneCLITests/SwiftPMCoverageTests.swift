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

    @Test func exportSwiftPMCoverageRecoversFromRawProfilesAfterAFailingTest() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-swiftpm-recover-\(UUID().uuidString)")
        let sourcesDir = tempRoot.appendingPathComponent("Sources/Sample")
        let testsDir = tempRoot.appendingPathComponent("Tests/SampleTests")
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: testsDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let manifest = """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(
                name: "Sample",
                targets: [
                    .target(name: "Sample"),
                    .testTarget(name: "SampleTests", dependencies: ["Sample"]),
                ]
            )
            """
        try Data(manifest.utf8).write(to: tempRoot.appendingPathComponent("Package.swift"))
        try Data("public func add(_ a: Int, _ b: Int) -> Int { a + b }\n".utf8)
            .write(to: sourcesDir.appendingPathComponent("Sample.swift"))
        let testSource = """
            import Sample
            import Testing

            @Test func failingExpectation() {
                #expect(add(1, 2) == 4)
            }
            """
        try Data(testSource.utf8).write(to: testsDir.appendingPathComponent("SampleTests.swift"))

        let testRun = try runSwift(
            ["test", "--package-path", tempRoot.path, "--enable-code-coverage"])
        #expect(testRun.exitCode != 0)

        let codecovPathOutput = try runProgram(
            ["swift"] + SwiftPMCommand.codecovPathArguments(packagePath: tempRoot.path),
            name: "`swift test --show-codecov-path`"
        ).output
        let build = SwiftPMBuild(
            binPathOutput: "",
            codecovPathOutput: String(decoding: codecovPathOutput, as: UTF8.self))
        #expect(!FileManager.default.fileExists(atPath: build.profilePath))

        var notes: [String] = []
        let exported = try exportSwiftPMCoverage(
            packagePath: tempRoot.path, note: { notes.append($0) })

        #expect(exported.incompleteCoverage)
        #expect(!FileManager.default.fileExists(atPath: build.profilePath))
        #expect(notes.contains { $0.contains("raw profile") })
        let decoded = try CoverageExport(json: exported.json)
        #expect(decoded.files.contains { $0.path.hasSuffix("Sample.swift") })
    }

    @Test func saveExportWritesValidNestedCoverageExportJSON() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-save-export-\(UUID().uuidString)")
        let sourcesDir = tempRoot.appendingPathComponent("Sources/Sample")
        let testsDir = tempRoot.appendingPathComponent("Tests/SampleTests")
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: testsDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let manifest = """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(
                name: "Sample",
                targets: [
                    .target(name: "Sample"),
                    .testTarget(name: "SampleTests", dependencies: ["Sample"]),
                ]
            )
            """
        try Data(manifest.utf8).write(to: tempRoot.appendingPathComponent("Package.swift"))
        try Data("public func add(_ a: Int, _ b: Int) -> Int { a + b }\n".utf8)
            .write(to: sourcesDir.appendingPathComponent("Sample.swift"))
        let testSource = """
            import Sample
            import Testing

            @Test func addsNumbers() {
                #expect(add(1, 2) == 3)
            }
            """
        try Data(testSource.utf8).write(to: testsDir.appendingPathComponent("SampleTests.swift"))

        let testRun = try runSwift(
            ["test", "--package-path", tempRoot.path, "--enable-code-coverage"])
        #expect(testRun.exitCode == 0)

        // Windows temp paths may use 8.3 short names (RUNNER~1) while llvm-cov records
        // the expanded long path, so match --sources against the exported file's folder.
        let baselineExport = try CoverageExport(
            json: exportSwiftPMCoverage(packagePath: tempRoot.path, note: { _ in }).json)
        let exportedSample = try #require(
            baselineExport.files.first { $0.path.hasSuffix("Sample.swift") })
        let sourcesPath = URL(fileURLWithPath: exportedSample.path)
            .deletingLastPathComponent().deletingLastPathComponent().path

        let savedExport = tempRoot.appendingPathComponent("nested/dir/export.json")
        let outputSite = tempRoot.appendingPathComponent("site")
        _ = try runProgram(
            [
                try #require(findCovaneExecutable()).path,
                "--package-path", tempRoot.path,
                "--sources", sourcesPath,
                "--output", outputSite.path,
                "--save-export", savedExport.path,
            ], name: "covane")

        #expect(FileManager.default.fileExists(atPath: savedExport.path))
        let decoded = try CoverageExport(json: Data(contentsOf: savedExport))
        #expect(decoded.files.contains { $0.path.hasSuffix("Sample.swift") })
    }

    private func runSwift(_ arguments: [String]) throws -> (exitCode: Int32, stderr: String) {
        let swiftURL = try #require(resolveExecutable("swift"))
        let process = Process()
        process.executableURL = swiftURL
        process.arguments = arguments
        let stderrPipe = Pipe()
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderrPipe
        try process.run()
        let errorData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: errorData, as: UTF8.self))
    }

}
