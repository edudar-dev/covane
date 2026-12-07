import Foundation
import Testing

@Suite struct ReportCLITests {
    @Test(arguments: [
        ["--published", "published-site"],
        ["--pages-ref", "refs/covane/pages"],
        ["--pages-branch", "gh-pages", "--remote", "upstream"],
    ])
    func reportRejectsUnsupportedBaselineFlags(extra: [String]) throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-report-cli-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let executable = try #require(findCovaneExecutable())
        let process = Process()
        process.executableURL = executable
        process.arguments =
            [
                "--export", tempRoot.appendingPathComponent("export.json").path,
                "--output", tempRoot.appendingPathComponent("site").path,
            ] + extra
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        _ = output.fileHandleForReading.readDataToEndOfFile()
        let stderr = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 1)
        #expect(!stderr.isEmpty)
    }
}
