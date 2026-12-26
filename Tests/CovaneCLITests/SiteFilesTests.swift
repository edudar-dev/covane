import Foundation
import Testing

@testable import CovaneCLI
@testable import CovaneCore

@Suite struct SiteFilesTests {
    @Test func missingTimingFileLeavesMeasurementsUnavailable() throws {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-missing-timing-\(UUID().uuidString)/timing.json")
        #expect(try readTestTiming(missing.path) == nil)
    }

    @Test func readTestTimingsOmitsRunDurationWhenOneOfMultipleFilesIsMissing() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-partial-timing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let existing = root.appendingPathComponent("unit.json")
        let missing = root.appendingPathComponent("browser.json")
        try Data(#"{"elapsedSeconds":5,"groups":[{"label":"unit","elapsedSeconds":5}]}"#.utf8)
            .write(to: existing)

        let merged = try readTestTimings([existing.path, missing.path])
        #expect(merged?.elapsedSeconds == nil)
        #expect(merged?.elapsedSeconds(for: "unit") == 5)
        #expect(try readTestTimings([missing.path]) == nil)
    }

    @Test func malformedTimingFileStillFails() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-invalid-timing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let timing = root.appendingPathComponent("timing.json")
        try Data("broken JSON".utf8).write(to: timing)
        #expect(throws: (any Error).self) { try readTestTiming(timing.path) }
    }

    @Test func writeCreatesNestedFoldersAndOverwritesExistingFiles() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-sitefiles-write-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try write([CoverageSite.File(path: "nested/index.html", contents: "first")], to: tempRoot)
        try write([CoverageSite.File(path: "nested/index.html", contents: "second")], to: tempRoot)

        let written = try String(
            contentsOf: tempRoot.appendingPathComponent("nested/index.html"),
            encoding: .utf8
        )
        #expect(written == "second")
    }

    @Test func readRunsReadsValidRunFoldersAndRejectsMissingTotals() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-sitefiles-runs-\(UUID().uuidString)")
        let runFolder = tempRoot.appendingPathComponent("abc1234")
        try FileManager.default.createDirectory(at: runFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let totals = RunTotals(
            commit: "abc1234",
            date: Date(timeIntervalSince1970: 1_796_000_000),
            tests: nil,
            files: []
        )
        try totals.json().write(to: runFolder.appendingPathComponent(RunTotals.fileName))

        let runs = try readRuns(in: tempRoot)
        #expect(runs.count == 1)
        #expect(runs[0].folder == "abc1234")

        let emptyRunFolder = tempRoot.appendingPathComponent("def5678")
        try FileManager.default.createDirectory(
            at: emptyRunFolder, withIntermediateDirectories: true)
        #expect(throws: CommandError.self) {
            try readRuns(in: tempRoot)
        }
    }

    @Test func writeHistoryPageWritesHTMLAndStylesheetBesideIt() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-sitefiles-history-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let run = HistoryRun(
            folder: "abc1234",
            totals: RunTotals(
                commit: "abc1234",
                date: Date(timeIntervalSince1970: 1_796_000_000),
                tests: nil,
                files: []
            )
        )
        let outputURL = tempRoot.appendingPathComponent("tests/index.html")
        try writeHistoryPage(title: "Covane", runs: [run], to: outputURL)

        #expect(FileManager.default.fileExists(atPath: outputURL.path))
        let stylesheetURL = outputURL.deletingLastPathComponent()
            .appendingPathComponent(HistoryPage.stylesheetPath)
        #expect(FileManager.default.fileExists(atPath: stylesheetURL.path))
        let latestURL = outputURL.deletingLastPathComponent()
            .appendingPathComponent(LatestRun.fileName)
        let latest = try LatestRun(json: Data(contentsOf: latestURL))
        #expect(latest == LatestRun(folder: "abc1234", commit: "abc1234", unavailable: nil))
    }

    @Test func junitFilesAndReadTestResultsLoadFolderAndNoteMissing() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-sitefiles-junit-\(UUID().uuidString)")
        let junitDir = tempRoot.appendingPathComponent("junit")
        try FileManager.default.createDirectory(at: junitDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let xml = """
            <testsuite name="Suite" tests="1" failures="0" errors="0" skipped="0" time="0.1">
              <testcase classname="Suite" name="testPass" time="0.1"/>
            </testsuite>
            """
        let xmlURL = junitDir.appendingPathComponent("unit.xml")
        try Data(xml.utf8).write(to: xmlURL)

        let files = try junitFiles([JUnitInput(label: "unit", path: junitDir.path)])
        #expect(files == [JUnitInput(label: "unit", path: xmlURL.path)])

        let results = try readTestResults(files)
        #expect(results.counts.total == 1)
        #expect(results.counts.passed == 1)

        var notes: [String] = []
        let missingDir = tempRoot.appendingPathComponent("missing").path
        let available = try availableJUnitFiles(
            [
                JUnitInput(label: nil, path: missingDir),
                JUnitInput(label: "unit", path: xmlURL.path),
            ],
            note: { notes.append($0) }
        )
        #expect(available == [JUnitInput(label: "unit", path: xmlURL.path)])
        #expect(notes.count == 1)
    }

}
