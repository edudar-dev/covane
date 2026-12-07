import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct RecordCLITests {
    @Test func recordCLIRecordsPassingCommandAndStreamsOutput() throws {
        let covaneURL = try #require(findCovaneExecutable())
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-record-pass-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let xmlURL = tempRoot.appendingPathComponent("nested/smoke/pass.xml")
        let result = try runCovane(
            covaneURL,
            [
                "record",
                "--output", xmlURL.path,
                "--suite", "smoke",
                "--name", "Passing check",
                "--",
            ]
                + shellCommand(
                    posix: "printf 'hello stdout\\n'; printf 'hello stderr\\n' >&2",
                    windows:
                        "[Console]::Out.Write(\"hello stdout`n\"); [Console]::Error.Write(\"hello stderr`n\")"
                )
        )

        #expect(result.status == 0)
        #expect(result.stdout == "hello stdout\n")
        #expect(result.stderr == "hello stderr\n")

        let parsed = try TestResults(junitXML: Data(contentsOf: xmlURL), label: "smoke")
        #expect(parsed.counts == TestCounts(total: 1, failed: 0, skipped: 0))
        let testCase = try #require(parsed.cases.first)
        #expect(testCase.suite == "smoke")
        #expect(testCase.name == "Passing check")
        #expect(testCase.outcome == .passed)
        #expect(testCase.seconds != nil)
    }

    @Test func recordCLIRecordsFailingCommandAndPassesExitCodeThrough() throws {
        let covaneURL = try #require(findCovaneExecutable())
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-record-fail-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let xmlURL = tempRoot.appendingPathComponent("fail.xml")
        let result = try runCovane(
            covaneURL,
            [
                "record",
                "--output", xmlURL.path,
                "--suite", "smoke",
                "--name", "Failing check",
                "--",
            ]
                + shellCommand(
                    posix: "printf 'out line\\n'; printf 'err line\\n' >&2; exit 7",
                    windows:
                        "[Console]::Out.Write(\"out line`n\"); [Console]::Error.Write(\"err line`n\"); exit 7"
                )
        )

        #expect(result.status == 7)
        #expect(result.stdout == "out line\n")
        #expect(result.stderr == "err line\n")

        let parsed = try TestResults(junitXML: Data(contentsOf: xmlURL), label: "smoke")
        #expect(parsed.counts == TestCounts(total: 1, failed: 1, skipped: 0))
        let testCase = try #require(parsed.cases.first)
        #expect(
            testCase.outcome
                == .failed(message: "Command exited with status 7", details: "err line\nout line"))
    }

    @Test func recordCLIRecordsLaunchFailureAndExitsNonZero() throws {
        let covaneURL = try #require(findCovaneExecutable())
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-record-missing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let xmlURL = tempRoot.appendingPathComponent("missing.xml")
        let missingCommand = tempRoot.appendingPathComponent("no-such-binary").path
        let result = try runCovane(
            covaneURL,
            [
                "record",
                "--output", xmlURL.path,
                "--suite", "smoke",
                "--name", "Missing binary",
                "--",
                missingCommand,
            ]
        )

        #expect(result.status == 1)
        #expect(result.stderr.contains("covane record:"))

        let parsed = try TestResults(junitXML: Data(contentsOf: xmlURL), label: "smoke")
        #expect(parsed.counts == TestCounts(total: 1, failed: 1, skipped: 0))
        let testCase = try #require(parsed.cases.first)
        if case .failed(let message, _) = testCase.outcome {
            #expect(!message.isEmpty)
        } else {
            Issue.record("Expected failed outcome")
        }
    }

    private struct CLIResult {
        let status: Int32
        let stdout: String
        let stderr: String
    }

    private func runCovane(_ executable: URL, _ arguments: [String]) throws -> CLIResult {
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        try process.run()
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return CLIResult(
            status: process.terminationStatus,
            stdout: String(decoding: outData, as: UTF8.self),
            stderr: String(decoding: errData, as: UTF8.self)
        )
    }

}
