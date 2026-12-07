import Foundation
import Testing

@Suite struct ReportCLITests {
    @Test(arguments: [
        (["--published", "published-site"], "--published is not yet supported"),
        (
            ["--pages-ref", "refs/covane/pages"],
            "--pages-ref refs/covane/pages is not yet supported"
        ),
        (
            ["--pages-branch", "gh-pages", "--remote", "upstream"],
            "--remote upstream is not yet supported"
        ),
    ])
    func reportRejectsUnsupportedBaselineFlags(extra: [String], expectedMessage: String) throws {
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
        #expect(String(decoding: stderr, as: UTF8.self).contains(expectedMessage))
    }
}
