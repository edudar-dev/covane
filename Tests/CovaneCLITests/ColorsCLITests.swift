import Foundation
import Testing

@Suite struct ColorsCLITests {
    /// Runs `covane colors` in `folder`, which holds the settings file if there is one.
    private func colors(
        _ arguments: [String] = [], in folder: URL
    ) throws -> (status: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = try #require(findCovaneExecutable())
        process.currentDirectoryURL = folder
        process.arguments = ["colors"] + arguments
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let stdout = output.fileHandleForReading.readDataToEndOfFile()
        let stderr = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (
            process.terminationStatus, String(decoding: stdout, as: UTF8.self),
            String(decoding: stderr, as: UTF8.self)
        )
    }

    private func temporaryFolder(settings: String? = nil) throws -> URL {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-colors-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if let settings {
            try Data(settings.utf8).write(to: folder.appendingPathComponent(".covane.json"))
        }
        return folder
    }

    @Test func thePrintedBlockPastedAsTheSettingsFilePrintsItself() throws {
        let folder = try temporaryFolder(
            settings: ##"{"hue":100,"dark":{"page":"#002a10"}}"##)
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try colors(in: folder)
        #expect(first.status == 0)
        #expect(first.stdout.contains(##""page": "#002a10""##))
        try Data(first.stdout.utf8).write(to: folder.appendingPathComponent(".covane.json"))
        let second = try colors(in: folder)
        #expect(second.status == 0)
        #expect(second.stdout == first.stdout)
    }

    @Test func warningsAndNotesStayOutOfTheBlock() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let result = try colors(
            [
                "--light-page", "#fff8c5", "--light-lines", "#ffffff",
                "--dark-high", "#ff9b8c",
            ], in: folder)
        #expect(result.status == 0)
        #expect(result.stderr.contains("covane: warning: light-lines is too faint"))
        #expect(result.stderr.contains("covane: warning: dark-high and dark-low are too alike"))
        #expect(result.stderr.contains("covane: note: light-high is fitted"))
        #expect(result.stdout.hasPrefix("{"))
        #expect(!result.stdout.contains("covane:"))
    }

    @Test func aBuildsSeriesWarningIsListed() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let result = try colors(
            ["--light-high", "#1668dc", "--light-low", "#c84b9b"], in: folder)
        #expect(
            result.stderr.contains(
                "covane: warning: the automatic light-branches is too like light-high"))
    }

    @Test func anOptionOfAReportIsAUsageError() throws {
        let folder = try temporaryFolder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let result = try colors(["--output", "site"], in: folder)
        #expect(result.status == 64)
        #expect(result.stderr.contains("usage: covane colors"))
        #expect(result.stdout.isEmpty)
    }
}
