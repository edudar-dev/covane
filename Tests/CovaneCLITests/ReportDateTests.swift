import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct ReportDateTests {
    private let fallback = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func usesFallbackWhenSourceDateEpochIsUnsetOrEmpty() throws {
        #expect(try reportDate(environment: [:], now: fallback) == fallback)
        #expect(try reportDate(environment: ["SOURCE_DATE_EPOCH": ""], now: fallback) == fallback)
    }

    @Test(arguments: [("0", 0.0), ("1781524800", 1_781_524_800.0)])
    func parsesValidUnixTimestamp(value: String, expectedSeconds: Double) throws {
        let result = try reportDate(
            environment: ["SOURCE_DATE_EPOCH": value], now: fallback)
        #expect(result == Date(timeIntervalSince1970: expectedSeconds))
    }

    @Test(arguments: ["not-a-number", "-1", "12.5", " 100 ", String(repeating: "9", count: 310)])
    func rejectsInvalidSourceDateEpoch(value: String) {
        #expect(throws: CommandError.self) {
            try reportDate(environment: ["SOURCE_DATE_EPOCH": value], now: fallback)
        }
    }

    @Test func unavailableCommandHonorsSourceDateEpoch() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-unavailable-epoch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let siteDir = tempRoot.appendingPathComponent("site")
        var environment = ProcessInfo.processInfo.environment
        environment["SOURCE_DATE_EPOCH"] = "1781524800"
        let result = try runUnavailable(
            ["unavailable", "--output", siteDir.path, "--reason", "Tests failed"],
            in: tempRoot,
            environment: environment
        )
        #expect(result.status == 0)
        let totalsData = try Data(contentsOf: siteDir.appendingPathComponent(RunTotals.fileName))
        let totals = try RunTotals(json: totalsData)
        #expect(totals.date == Date(timeIntervalSince1970: 1_781_524_800))
    }

    @Test func unavailableCommandRejectsInvalidSourceDateEpoch() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-unavailable-bad-epoch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let siteDir = tempRoot.appendingPathComponent("site")
        var environment = ProcessInfo.processInfo.environment
        environment["SOURCE_DATE_EPOCH"] = "not-a-number"
        let result = try runUnavailable(
            ["unavailable", "--output", siteDir.path, "--reason", "Tests failed"],
            in: tempRoot,
            environment: environment
        )
        #expect(result.status != 0)
        #expect(result.stderr.contains("SOURCE_DATE_EPOCH"))
    }

    private func runUnavailable(
        _ arguments: [String], in directory: URL, environment: [String: String]
    ) throws -> (status: Int32, stderr: String) {
        let process = Process()
        process.executableURL = try #require(findCovaneExecutable())
        process.currentDirectoryURL = directory
        process.arguments = arguments
        process.environment = environment
        let errors = Pipe()
        process.standardOutput = Pipe()
        process.standardError = errors
        try process.run()
        let stderr = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: stderr, as: UTF8.self))
    }
}
