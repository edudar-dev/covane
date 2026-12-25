import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct ReportCLITests {
    @Test func reportUsesCloudPublishedSourceWithStubCLIForBaselineSparklineAndHistoryTab()
        throws
    {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-report-cloud-pub-\(UUID().uuidString)")
        let binDir = tempRoot.appendingPathComponent("bin")
        let sourcesDir = tempRoot.appendingPathComponent("Sources/Demo")
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let sourceFile = sourcesDir.appendingPathComponent("Sample.swift")
        try Data("func demo() {\n    _ = 1\n}\n".utf8).write(to: sourceFile)

        let remoteDir = tempRoot.appendingPathComponent("remote-runs")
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
            let runDir = remoteDir.appendingPathComponent(sha)
            try FileManager.default.createDirectory(at: runDir, withIntermediateDirectories: true)
            try totals.json().write(to: runDir.appendingPathComponent(RunTotals.fileName))
        }

        // Stub `aws`: `s3 ls` exits 0; `s3 sync ... <localDir>` copies remote-runs into <localDir>.
        try writeStubExecutable(
            named: "aws",
            in: binDir,
            posix: """
                if [ "$1" = "s3" ] && [ "$2" = "ls" ]; then exit 0; fi
                if [ "$1" = "s3" ] && [ "$2" = "sync" ]; then
                  cp -R "\(remoteDir.path)/." "$4/"
                  exit 0
                fi
                echo "unexpected aws args: $*" >&2
                exit 1
                """,
            windows: """
                if "%1"=="s3" if "%2"=="ls" exit /b 0
                if "%1"=="s3" if "%2"=="sync" (
                  xcopy /E /I /Y "\(remoteDir.path)\\*" "%~4\\" >nul
                  exit /b 0
                )
                echo unexpected aws args 1>&2
                exit /b 1
                """
        )

        let exportURL = tempRoot.appendingPathComponent("export.json")
        try Data(minimalExportJSON(filePath: sourceFile.path).utf8).write(to: exportURL)
        let siteDir = tempRoot.appendingPathComponent("site")

        let result = try runCovane(
            [
                "--export", exportURL.path,
                "--sources", tempRoot.appendingPathComponent("Sources").path,
                "--output", siteDir.path,
                "--published", "s3://my-bucket/covane",
                "--commit", "3333333",
                "--subject", "Cloud baseline",
            ],
            in: tempRoot,
            environment: environmentWithPrependedPath(binDir)
        )
        #expect(result.status == 0)
        let indexHTML = try String(
            contentsOf: siteDir.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(indexHTML.contains(">Change<"))
        #expect(indexHTML.contains(#"<path class="trend-lines trend-line""#))
        #expect(indexHTML.contains("href=\"../index.html\""))
        #expect(!indexHTML.contains("Published baseline could not be loaded."))
    }

    @Test func reportRedactsStderrAndShowsSafeNoticeOnCloudPublishedError() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-report-cloud-err-\(UUID().uuidString)")
        let binDir = tempRoot.appendingPathComponent("bin")
        let sourcesDir = tempRoot.appendingPathComponent("Sources/Demo")
        try FileManager.default.createDirectory(at: binDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: sourcesDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let sourceFile = sourcesDir.appendingPathComponent("Sample.swift")
        try Data("func demo() {\n    _ = 1\n}\n".utf8).write(to: sourceFile)

        try writeStubExecutable(
            named: "gcloud",
            in: binDir,
            posix: """
                echo "403 Forbidden https://user:secretpass@storage.googleapis.com?token=tok123" >&2
                exit 1
                """,
            windows: """
                echo 403 Forbidden https://user:secretpass@storage.googleapis.com?token=tok123 1>&2
                exit /b 1
                """
        )

        let exportURL = tempRoot.appendingPathComponent("export.json")
        try Data(minimalExportJSON(filePath: sourceFile.path).utf8).write(to: exportURL)
        let siteDir = tempRoot.appendingPathComponent("site")

        let result = try runCovane(
            [
                "--export", exportURL.path,
                "--sources", tempRoot.appendingPathComponent("Sources").path,
                "--output", siteDir.path,
                "--published", "gs://my-bucket/covane",
                "--commit", "1111111",
                "--subject", "Test",
            ],
            in: tempRoot,
            environment: environmentWithPrependedPath(binDir)
        )
        #expect(result.status == 0)
        #expect(result.stderr.contains("covane: note:"))
        #expect(!result.stderr.contains("secretpass"))
        #expect(!result.stderr.contains("tok123"))
        #expect(result.stderr.contains("***"))
        let indexHTML = try String(
            contentsOf: siteDir.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(indexHTML.contains("Published baseline could not be loaded."))
        #expect(!indexHTML.contains("secretpass"))
        #expect(!indexHTML.contains("tok123"))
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
        #expect(indexHTML.contains(#"<path class="trend-lines trend-line""#))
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

    #if os(macOS)
        @Test func reportFindsSourcesUnderPrivateTmp() throws {
            // The temporary directory is under /private/var, and Foundation shortens that
            // too, but the reported failure is a checkout under /private/tmp.
            let tempRoot = URL(fileURLWithPath: "/private/tmp")
                .appendingPathComponent("covane-private-tmp-\(UUID().uuidString)")
            let rootPath = "/private/tmp/\(tempRoot.lastPathComponent)"
            try FileManager.default.createDirectory(
                atPath: "\(rootPath)/Sources/Demo", withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(atPath: rootPath) }
            let sourcePath = "\(rootPath)/Sources/Demo/Sample.swift"
            try Data("func demo() {\n    _ = 1\n}\n".utf8).write(
                to: URL(fileURLWithPath: sourcePath))
            try Data(minimalExportJSON(filePath: sourcePath).utf8).write(
                to: URL(fileURLWithPath: "\(rootPath)/export.json"))

            let result = try runCovane(
                [
                    "--export", "export.json", "--sources", "\(rootPath)/Sources",
                    "--output", "site",
                ],
                in: URL(fileURLWithPath: rootPath))

            #expect(result.status == 0, "\(result.stderr)")
            let page = try String(
                contentsOfFile: "\(rootPath)/site/coverage/Demo/Sample.swift.html",
                encoding: .utf8)
            #expect(!page.contains(tempRoot.lastPathComponent))
        }
    #endif

    @Test func discoversBrandingSettingsInWorkingDirectory() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data(#"{"hue":320}"#.utf8).write(to: directory.appendingPathComponent(".covane.json"))
        let result = try runCovane(
            ["unavailable", "--output", "site", "--reason", "Tests failed"], in: directory)
        #expect(result.status == 0)
        let css = try String(
            contentsOf: directory.appendingPathComponent("site/report.css"), encoding: .utf8)
        #expect(css.contains("--brand-hue: 320;"))
    }

    @Test(
        arguments: [
            ["--output", "site"],
            ["history", "--runs", "runs", "--output", "history.html"],
            ["unavailable", "--output", "site", "--reason", "Tests failed"],
            ["publish", "--site", "site", "--output", "published"],
        ], [["--hue", "invalid"], ["--light-page", "oops"]])
    func invalidBrandingOptionsPrintUsageAndExit64(
        command: [String], invalidOption: [String]
    ) throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let result = try runCovane(command + invalidOption, in: directory)
        #expect(result.status == 64)
        #expect(result.stderr.contains("usage: covane"))
    }

    @Test func historyWarnsOfARecordedSeriesThatNoChosenColourSetsApart() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-history-warning-\(UUID().uuidString)")
        let runFolder = folder.appendingPathComponent("runs/1111111")
        try FileManager.default.createDirectory(at: runFolder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let count = LineSummary(count: 4, covered: 2)
        let totals = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 0), tests: nil,
            files: [
                FileTotals(
                    relativePath: "Demo.swift", lines: count,
                    branches: CoverageCount(total: 4, covered: 2))
            ])
        try totals.json().write(to: runFolder.appendingPathComponent(RunTotals.fileName))

        let result = try runCovane(
            [
                "history", "--runs", "runs", "--output", "runs/index.html",
                "--light-high", "#1668dc", "--light-low", "#c84b9b",
            ], in: folder)

        #expect(result.status == 0)
        #expect(result.stderr.contains("covane: warning: the automatic light-branches is too like"))
    }

    @Test func missingExportWritesASummaryWithTheTestResults() throws {
        let run = try reportExpectingFailure(
            files: ["results/tests.xml": Self.junitXML],
            arguments: ["--junit", "unit=results", "--commit", "abc1234"])

        #expect(run.status == 1)
        #expect(run.summary.contains("### Coverage at abc1234"))
        #expect(
            run.summary.contains(
                "**Coverage unavailable:** There is no coverage export at coverage.json."))
        #expect(run.summary.contains("**2 tests**: 1 passed, 1 failed, 0 skipped."))
        #expect(run.summary.contains("- unit: 1 passed, 1 failed, 0 skipped"))
    }

    @Test func missingExportWithoutJUnitResultsWritesOnlyTheReason() throws {
        let run = try reportExpectingFailure(arguments: ["--junit", "unit=results"])

        #expect(run.status == 1)
        #expect(run.summary.contains("There is no coverage export at coverage.json."))
        #expect(!run.summary.contains("passed"))
    }

    @Test func unreadableJUnitFileDoesNotHideTheReasonOrTheOtherResults() throws {
        let run = try reportExpectingFailure(
            files: [
                "results/tests.xml": Self.junitXML, "results/truncated.xml": "<testsuites><",
            ],
            arguments: ["--junit", "results"])

        #expect(run.status == 1)
        #expect(run.summary.contains("There is no coverage export at coverage.json."))
        #expect(run.summary.contains("**2 tests**"))
        #expect(run.stderr.contains("truncated.xml"))
    }

    @Test func unreadableBaselineWritesASummary() throws {
        let run = try reportExpectingFailure(
            files: ["coverage.json": Self.emptyExportJSON],
            arguments: ["--baseline", "earlier.json"])

        #expect(run.status == 1)
        #expect(
            run.summary.contains("**Coverage unavailable:** cannot read baseline earlier.json"))
    }

    private static let emptyExportJSON = """
        {"type": "llvm.coverage.json.export", "version": "2.0.1", "data": [{"files": []}]}
        """

    private static let junitXML = """
        <testsuite name="Demo" tests="2">
          <testcase classname="Demo" name="passes"/>
          <testcase classname="Demo" name="fails"><failure message="no"/></testcase>
        </testsuite>
        """

    /// Runs the report on `coverage.json`, which is there only if `files` writes it, in a
    /// temporary folder of its own.
    private func reportExpectingFailure(
        files: [String: String] = [:], arguments: [String]
    ) throws -> (status: Int32, stderr: String, summary: String) {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-report-unavailable-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for (path, contents) in files {
            let file = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(contents.utf8).write(to: file)
        }
        let result = try runCovane(
            ["--export", "coverage.json", "--output", "site", "--summary", "summary.md"]
                + arguments,
            in: folder)
        let summary = try String(
            contentsOf: folder.appendingPathComponent("summary.md"), encoding: .utf8)
        return (result.status, result.stderr, summary)
    }

    private func runCovane(
        _ arguments: [String],
        in directory: URL,
        environment: [String: String]? = nil
    ) throws -> (status: Int32, stdout: String, stderr: String) {
        let executable = try #require(findCovaneExecutable())
        let process = Process()
        process.executableURL = executable
        process.currentDirectoryURL = directory
        process.arguments = arguments
        if let environment {
            process.environment = environment
        }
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
