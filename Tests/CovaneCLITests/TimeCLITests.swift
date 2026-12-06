import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

#if os(Windows)
    private let timeTestStatuses: [Int32] = [0, 7]
#else
    private let timeTestStatuses: [Int32] = [0, 7, 143]
#endif

@Suite struct TimeCLITests {
    @Test(arguments: timeTestStatuses)
    func timeWritesMeasurementsAndPreservesCommandStatus(status: Int32) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-time-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let process = Process()
        let executable = try #require(findCovaneExecutable())
        process.executableURL = executable
        let timingURL = root.appendingPathComponent("nested/timing.json")
        let posixCommand = status == 143 ? "kill -TERM $$" : "exit \(status)"
        process.arguments =
            [
                "time", "--output", timingURL.path, "--group", "unit", "--",
            ]
            + shellCommand(
                posix: "printf 'runner output'; printf 'runner error' >&2; " + posixCommand,
                windows:
                    "[Console]::Out.Write('runner output'); [Console]::Error.Write('runner error'); exit \(status)"
            )
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let stdout = output.fileHandleForReading.readDataToEndOfFile()
        let stderr = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == status)
        #expect(String(decoding: stdout, as: UTF8.self) == "runner output")
        #expect(String(decoding: stderr, as: UTF8.self) == "runner error")
        let timing = try TestTiming(json: Data(contentsOf: timingURL))
        let elapsed = try #require(timing.elapsedSeconds)
        #expect(elapsed.isFinite && elapsed >= 0)
        #expect(timing.elapsedSeconds(for: "unit") == elapsed)
    }
    @Test func failedLaunchClearsEarlierMeasurement() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-time-launch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let output = root.appendingPathComponent("timing.json")
        try Data(#"{"elapsedSeconds":999}"#.utf8).write(to: output)
        let options = try TimeOptions(arguments: [
            "--output", output.path, "--", root.appendingPathComponent("missing").path,
        ])
        #expect(throws: (any Error).self) { try runTime(options: options) }
        let timing = try TestTiming(json: Data(contentsOf: output))
        #expect(timing.elapsedSeconds == nil)
    }

}
