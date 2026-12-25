import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct PagesBranchTests {
    @Test func pagesBranchReadsPublishedRunsFromNestedSubdirectory() throws {
        let covaneURL = try #require(findCovaneExecutable())

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-pages-branch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let originURL = tempRoot.appendingPathComponent("origin.git")
        let workURL = tempRoot.appendingPathComponent("work")

        try runTool("git", ["init", "--bare", originURL.path], in: tempRoot)
        try runTool("git", ["clone", originURL.path, workURL.path], in: tempRoot)
        try runTool("git", ["config", "user.name", "Test"], in: workURL)
        try runTool("git", ["config", "user.email", "test@example.com"], in: workURL)

        // Create gh-pages branch with two published runs under tests/<sha>/totals.json.
        try runTool("git", ["checkout", "--orphan", "gh-pages"], in: workURL)
        let olderRun = RunTotals(
            commit: "1111111",
            date: Date(timeIntervalSince1970: 1_796_000_000),
            tests: nil,
            files: [
                FileTotals(
                    relativePath: "Demo/Sample.swift", lines: LineSummary(count: 4, covered: 1))
            ]
        )
        let newerRun = RunTotals(
            commit: "2222222",
            date: Date(timeIntervalSince1970: 1_796_086_400),
            tests: nil,
            files: [
                FileTotals(
                    relativePath: "Demo/Sample.swift", lines: LineSummary(count: 4, covered: 2))
            ]
        )
        for (sha, totals) in [("1111111", olderRun), ("2222222", newerRun)] {
            let runDir = workURL.appendingPathComponent("tests/\(sha)")
            try FileManager.default.createDirectory(at: runDir, withIntermediateDirectories: true)
            try totals.json().write(to: runDir.appendingPathComponent(RunTotals.fileName))
        }
        try runTool("git", ["add", "tests"], in: workURL)
        try runTool("git", ["commit", "-m", "Publish runs"], in: workURL)
        try runTool("git", ["push", "origin", "gh-pages"], in: workURL)

        // Switch to main with a nested package directory.
        try runTool("git", ["checkout", "--orphan", "main"], in: workURL)
        try runTool("git", ["rm", "-rf", "."], in: workURL)
        let packageDir = workURL.appendingPathComponent("nested/package")
        let sourcesDir = packageDir.appendingPathComponent("Sources")
        let demoDir = sourcesDir.appendingPathComponent("Demo")
        try FileManager.default.createDirectory(at: demoDir, withIntermediateDirectories: true)
        let sourceFile = demoDir.appendingPathComponent("Sample.swift")
        try Data("func demo() {\n    _ = 1\n}\n".utf8).write(to: sourceFile)
        try runTool("git", ["add", "nested"], in: workURL)
        try runTool("git", ["commit", "-m", "Initial commit"], in: workURL)

        let exportURL = packageDir.appendingPathComponent("export.json")
        try Data(minimalExportJSON(filePath: sourceFile.path).utf8).write(to: exportURL)
        let siteDir = packageDir.appendingPathComponent("site")

        let result = try runTool(
            covaneURL.path,
            [
                "--export", exportURL.path,
                "--sources", sourcesDir.path,
                "--output", siteDir.path,
                "--pages-branch", "gh-pages",
            ],
            in: packageDir
        )

        #expect(!result.stderr.contains("has no runs under tests/"))
        let indexHTML = try String(
            contentsOf: siteDir.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(indexHTML.contains(">Change<"))
        #expect(indexHTML.contains(#"<path class="trend-lines trend-line""#))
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

    private struct ToolOutput {
        let stdout: String
        let stderr: String
    }

    @discardableResult
    private func runTool(
        _ path: String, _ arguments: [String], in directory: URL
    ) throws -> ToolOutput {
        let process = Process()
        try configureProcess(process, command: [path] + arguments)
        process.currentDirectoryURL = directory
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        try process.run()
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let stdout = String(decoding: outData, as: UTF8.self)
        let stderr = String(decoding: errData, as: UTF8.self)
        guard process.terminationStatus == 0 else {
            struct ToolError: Error, CustomStringConvertible {
                let description: String
            }
            throw ToolError(description: "\(path) exited \(process.terminationStatus): \(stderr)")
        }
        return ToolOutput(stdout: stdout, stderr: stderr)
    }

    @Test func pagesBranchLoadsRunsFromCustomRefAndNonOriginRemote() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-pages-custom-ref-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let remoteURL = tempRoot.appendingPathComponent("remote.git")
        let workURL = tempRoot.appendingPathComponent("work")
        try Git(directory: tempRoot).run(["init", "--bare", remoteURL.path])
        try Git(directory: tempRoot).run(["clone", remoteURL.path, workURL.path])
        let workGit = Git(directory: workURL)
        try workGit.run(["config", "user.name", "Test"])
        try workGit.run(["config", "user.email", "test@example.com"])
        try workGit.run(["checkout", "--orphan", "pages"])

        let totals = RunTotals(
            commit: "aaaa111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [
                FileTotals(
                    relativePath: "Demo/Sample.swift", lines: LineSummary(count: 2, covered: 1))
            ])
        let runDir = workURL.appendingPathComponent("tests/aaaa111")
        try FileManager.default.createDirectory(at: runDir, withIntermediateDirectories: true)
        try totals.json().write(to: runDir.appendingPathComponent(RunTotals.fileName))
        try workGit.run(["add", "tests"])
        try workGit.run(["commit", "-m", "Publish"])
        try workGit.run(["remote", "rename", "origin", "mirror"])
        try workGit.run(["push", "mirror", "HEAD:refs/covane/pages"])

        let result = PagesBranch(
            ref: try GitRef("refs/covane/pages"), remote: "mirror", repository: workGit,
            note: { _ in }
        ).loadRuns()
        #expect(result.runs.count == 1)
        #expect(result.runs.first?.commit == "aaaa111")
        #expect(result.notice == nil)
    }

    @Test func pagesBranchNoticeReflectsFetchFailureCleanEmptyAndUnreadableRuns() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-pages-notice-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let remoteURL = tempRoot.appendingPathComponent("remote.git")
        let workURL = tempRoot.appendingPathComponent("work")
        try Git(directory: tempRoot).run(["init", "--bare", remoteURL.path])
        try Git(directory: tempRoot).run(["clone", remoteURL.path, workURL.path])
        let workGit = Git(directory: workURL)
        try workGit.run(["config", "user.name", "Test"])
        try workGit.run(["config", "user.email", "test@example.com"])

        // 1. Missing ref -> fetch fails -> notice is non-nil.
        let missing = PagesBranch(
            ref: try GitRef("refs/covane/missing"), remote: "origin", repository: workGit,
            note: { _ in }
        ).loadRuns()
        #expect(missing.runs.isEmpty)
        #expect(missing.notice != nil)

        // 2. Clean empty branch (no tests/ folder) -> notice is nil.
        try workGit.run(["checkout", "--orphan", "empty-pages"])
        try Data().write(to: workURL.appendingPathComponent(".nojekyll"))
        try workGit.run(["add", ".nojekyll"])
        try workGit.run(["commit", "-m", "Empty"])
        try workGit.run(["push", "origin", "HEAD:refs/heads/empty-pages"])

        let cleanEmpty = PagesBranch(
            ref: try GitRef("empty-pages"), remote: "origin", repository: workGit, note: { _ in }
        ).loadRuns()
        #expect(cleanEmpty.runs.isEmpty)
        #expect(cleanEmpty.notice == nil)

        // 3. Discovered run is unreadable -> notice is non-nil.
        let badDir = workURL.appendingPathComponent("tests/bad1111")
        try FileManager.default.createDirectory(at: badDir, withIntermediateDirectories: true)
        try Data("{not-json".utf8).write(to: badDir.appendingPathComponent(RunTotals.fileName))
        try workGit.run(["add", "tests"])
        try workGit.run(["commit", "-m", "Bad run"])
        try workGit.run(["push", "origin", "HEAD:refs/heads/empty-pages"])

        let allBad = PagesBranch(
            ref: try GitRef("empty-pages"), remote: "origin", repository: workGit, note: { _ in }
        ).loadRuns()
        #expect(allBad.runs.isEmpty)
        #expect(allBad.notice != nil)

        // 4. Partial skip with one valid run -> notice is nil and valid run is returned.
        let goodDir = workURL.appendingPathComponent("tests/good111")
        try FileManager.default.createDirectory(at: goodDir, withIntermediateDirectories: true)
        let goodTotals = RunTotals(
            commit: "good111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        try goodTotals.json().write(to: goodDir.appendingPathComponent(RunTotals.fileName))
        try workGit.run(["add", "tests"])
        try workGit.run(["commit", "-m", "Good run"])
        try workGit.run(["push", "origin", "HEAD:refs/heads/empty-pages"])

        let partial = PagesBranch(
            ref: try GitRef("empty-pages"), remote: "origin", repository: workGit, note: { _ in }
        ).loadRuns()
        #expect(partial.runs.count == 1)
        #expect(partial.notice == nil)
    }

}
