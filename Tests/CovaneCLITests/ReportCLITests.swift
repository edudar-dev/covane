import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct ReportCLITests {
    @Test(arguments: [
        "s3://my-bucket/covane",
        "gs://my-bucket/covane",
        "https://account.blob.core.windows.net/container/covane",
    ])
    func reportRejectsUnsupportedCloudPublishedSources(source: String) throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-report-cli-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let result = try runCovane(
            [
                "--export", tempRoot.appendingPathComponent("export.json").path,
                "--output", tempRoot.appendingPathComponent("site").path,
                "--published", source,
            ],
            in: tempRoot
        )
        #expect(result.status == 1)
        #expect(result.stderr.contains("not yet supported"))
    }

    @Test func reportUsesLocalPublishedFolderForBaselineSparklineAndHistoryTab() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-report-local-pub-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let sourcesDir = tempRoot.appendingPathComponent("Sources/Demo")
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        let sourceFile = sourcesDir.appendingPathComponent("Sample.swift")
        try Data("func demo() {\n    _ = 1\n}\n".utf8).write(to: sourceFile)

        let publishedDir = tempRoot.appendingPathComponent("published")
        let olderRun = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [
                FileTotals(
                    relativePath: "Demo/Sample.swift", lines: LineSummary(count: 4, covered: 1))
            ])
        let newerRun = RunTotals(
            commit: "2222222", date: Date(timeIntervalSince1970: 1_796_086_400), tests: nil,
            files: [
                FileTotals(
                    relativePath: "Demo/Sample.swift", lines: LineSummary(count: 4, covered: 2))
            ])
        for (sha, totals) in [("1111111", olderRun), ("2222222", newerRun)] {
            let runDir = publishedDir.appendingPathComponent("tests/\(sha)")
            try FileManager.default.createDirectory(at: runDir, withIntermediateDirectories: true)
            try totals.json().write(to: runDir.appendingPathComponent(RunTotals.fileName))
        }

        let exportURL = tempRoot.appendingPathComponent("export.json")
        try Data(minimalExportJSON(filePath: sourceFile.path).utf8).write(to: exportURL)
        let siteDir = tempRoot.appendingPathComponent("site")

        let result = try runCovane(
            [
                "--export", exportURL.path,
                "--sources", tempRoot.appendingPathComponent("Sources").path,
                "--output", siteDir.path,
                "--published", publishedDir.path,
                "--commit", "3333333",
                "--subject", "Local baseline",
            ],
            in: tempRoot
        )
        #expect(result.status == 0)
        let indexHTML = try String(
            contentsOf: siteDir.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(indexHTML.contains(">Change<"))
        #expect(indexHTML.contains("<polyline"))
        #expect(indexHTML.contains("href=\"../index.html\""))
        #expect(!indexHTML.contains("Published baseline could not be loaded."))
    }

    @Test func reportRedactsStderrAndShowsSafeNoticeOnFailedFetchButNotOnCleanEmptySource() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-report-notice-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let sourcesDir = tempRoot.appendingPathComponent("Sources/Demo")
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        let sourceFile = sourcesDir.appendingPathComponent("Sample.swift")
        try Data("func demo() {\n    _ = 1\n}\n".utf8).write(to: sourceFile)

        let exportURL = tempRoot.appendingPathComponent("export.json")
        try Data(minimalExportJSON(filePath: sourceFile.path).utf8).write(to: exportURL)

        // 1. Failed fetch with secret in remote URL -> redacted stderr + safe baselineNotice in HTML.
        let repoDir = tempRoot.appendingPathComponent("repo")
        try FileManager.default.createDirectory(at: repoDir, withIntermediateDirectories: true)
        let repoGit = Git(directory: repoDir)
        try repoGit.run(["init", "--quiet"])
        try repoGit.run([
            "remote", "add", "secretremote", "https://127.0.0.1:1/repo.git?token=supersecret",
        ])

        let failedSiteDir = tempRoot.appendingPathComponent("site-failed")
        let failedResult = try runCovane(
            [
                "--export", exportURL.path,
                "--sources", tempRoot.appendingPathComponent("Sources").path,
                "--output", failedSiteDir.path,
                "--pages-ref", "refs/covane/pages",
                "--remote", "secretremote",
                "--commit", "1111111",
                "--subject", "Test",
            ],
            in: repoDir
        )
        #expect(failedResult.status == 0)
        #expect(!failedResult.stderr.contains("supersecret"))
        #expect(failedResult.stderr.contains("?token=***"))

        let failedHTML = try String(
            contentsOf: failedSiteDir.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(failedHTML.contains("Published baseline could not be loaded."))
        #expect(!failedHTML.contains("supersecret"))
        #expect(!failedHTML.contains("127.0.0.1"))

        // 2. Clean empty published folder -> no baselineNotice in HTML.
        let emptyPublishedDir = tempRoot.appendingPathComponent("empty-published")
        try FileManager.default.createDirectory(
            at: emptyPublishedDir, withIntermediateDirectories: true)
        let cleanSiteDir = tempRoot.appendingPathComponent("site-clean")
        let cleanResult = try runCovane(
            [
                "--export", exportURL.path,
                "--sources", tempRoot.appendingPathComponent("Sources").path,
                "--output", cleanSiteDir.path,
                "--published", emptyPublishedDir.path,
                "--commit", "1111111",
                "--subject", "Test",
            ],
            in: tempRoot
        )
        #expect(cleanResult.status == 0)
        let cleanHTML = try String(
            contentsOf: cleanSiteDir.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(!cleanHTML.contains("Published baseline could not be loaded."))
    }

    @Test func localPublishedRunsReturnsNoticeWhenFolderIsMissing() throws {
        let missingDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-missing-published-\(UUID().uuidString)")
        let result = localPublishedRuns(in: missingDir.path)
        #expect(result.runs.isEmpty)
        #expect(result.notice == "Published baseline could not be loaded.")
    }

    @Test func localPublishedRunsReturnsNoticeWhenAllRunsAreUnreadable() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-unreadable-pub-\(UUID().uuidString)")
        let badRunDir = tempRoot.appendingPathComponent("tests/1111111")
        try FileManager.default.createDirectory(at: badRunDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Data("not-json".utf8).write(to: badRunDir.appendingPathComponent(RunTotals.fileName))

        let result = localPublishedRuns(in: tempRoot.path)
        #expect(result.runs.isEmpty)
        #expect(result.notice == "Published baseline runs could not be read.")
    }

    @Test func localPublishedRunsSkipsUnreadableRunWithoutNoticeWhenValidRunExists() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-partial-pub-\(UUID().uuidString)")
        let goodRunDir = tempRoot.appendingPathComponent("tests/1111111")
        let badRunDir = tempRoot.appendingPathComponent("tests/2222222")
        try FileManager.default.createDirectory(at: goodRunDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: badRunDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let validTotals = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        try validTotals.json().write(to: goodRunDir.appendingPathComponent(RunTotals.fileName))
        try Data("not-json".utf8).write(to: badRunDir.appendingPathComponent(RunTotals.fileName))

        let result = localPublishedRuns(in: tempRoot.path)
        #expect(result.runs.map(\.commit) == ["1111111"])
        #expect(result.notice == nil)
    }

    private func runCovane(
        _ arguments: [String], in directory: URL
    ) throws -> (status: Int32, stdout: String, stderr: String) {
        let executable = try #require(findCovaneExecutable())
        let process = Process()
        process.executableURL = executable
        process.currentDirectoryURL = directory
        process.arguments = arguments
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let stdout = output.fileHandleForReading.readDataToEndOfFile()
        let stderr = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (
            process.terminationStatus,
            String(decoding: stdout, as: UTF8.self),
            String(decoding: stderr, as: UTF8.self)
        )
    }

    private func minimalExportJSON(filePath: String) -> String {
        """
        {
          "data": [{
            "files": [{
              "filename": "\(filePath)",
              "segments": [[1, 13, 1, true, true, false], [2, 10, 0, true, false, false]],
              "branches": [],
              "expansions": [],
              "mcdc_records": [],
              "summary": {
                "branches": {"count": 0, "covered": 0, "notcovered": 0, "percent": 0},
                "functions": {"count": 1, "covered": 1, "percent": 100},
                "instantiations": {"count": 1, "covered": 1, "percent": 100},
                "lines": {"count": 2, "covered": 2, "percent": 100},
                "mcdc": {"count": 0, "covered": 0, "notcovered": 0, "percent": 0},
                "regions": {"count": 1, "covered": 1, "notcovered": 0, "percent": 100}
              }
            }]
          }],
          "type": "llvm.coverage.json.export",
          "version": "3.0.1"
        }
        """
    }
}
