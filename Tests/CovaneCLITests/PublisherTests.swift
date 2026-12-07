import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct PublisherTests {
    @Test(arguments: [Double?(5), nil])
    func publisherPublishesSiteAndUnavailableRunToPagesBranch(elapsed: Double?) throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-test-\(UUID().uuidString)")
        let originURL = tempRoot.appendingPathComponent("origin.git")
        let repoURL = tempRoot.appendingPathComponent("repo")
        let siteURL = tempRoot.appendingPathComponent("site")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Git(directory: tempRoot).run(["init", "--bare", originURL.path])
        try Git(directory: tempRoot).run(["clone", originURL.path, repoURL.path])
        let repoGit = Git(directory: repoURL)
        try repoGit.run(["config", "user.name", "Test"])
        try repoGit.run(["config", "user.email", "test@example.com"])
        try Data("readme".utf8).write(to: repoURL.appendingPathComponent("README.md"))
        try repoGit.run(["add", "README.md"])
        try repoGit.run(["commit", "--quiet", "-m", "Initial"])
        try repoGit.run(["push", "--quiet", "origin", "HEAD"])

        let totals = RunTotals(
            commit: "1111111",
            date: Date(timeIntervalSince1970: 1_796_000_000),
            tests: nil,
            files: []
        )
        try Data("<html></html>".utf8).write(to: siteURL.appendingPathComponent("index.html"))
        try totals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        let options = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--pages-branch", "gh-pages",
            "--title", "Covane",
            "--commit", "1111111",
            "--subject", "First run",
        ])
        let message = try Publisher(options: options, directory: repoURL).publish()
        #expect(message == "Published 1111111 on gh-pages")

        let timingURL = tempRoot.appendingPathComponent("timing.json")
        if let elapsed {
            try Data("{\"elapsedSeconds\":\(elapsed)}".utf8).write(to: timingURL)
        }
        let unavailableOptions = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--pages-branch", "gh-pages",
            "--title", "Covane",
            "--commit", "2222222",
            "--subject", "Failed tests",
            "--test-timing", timingURL.path,
            "--tests-outcome", "failure",
            "--report-outcome", "skipped",
        ])
        let unavailableMessage = try Publisher(options: unavailableOptions, directory: repoURL)
            .publish()
        #expect(unavailableMessage == "Published 2222222 on gh-pages")

        try repoGit.run(["fetch", "--quiet", "origin", "refs/heads/gh-pages"])
        let measuredJSON = try repoGit.run(["show", "FETCH_HEAD:tests/2222222/totals.json"])
        #expect(try RunTotals(json: Data(measuredJSON.utf8)).elapsedTestSeconds == elapsed)
        let history = try repoGit.run(["show", "FETCH_HEAD:tests/index.html"])
        #expect(history.contains("1111111"))
        #expect(history.contains("2222222"))
    }

    @Test func publisherPublishesBuiltSiteWhenTestsFailedAndReportSucceeded() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-failed-tests-\(UUID().uuidString)")
        let originURL = tempRoot.appendingPathComponent("origin.git")
        let repoURL = tempRoot.appendingPathComponent("repo")
        let siteURL = tempRoot.appendingPathComponent("site")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Git(directory: tempRoot).run(["init", "--bare", originURL.path])
        try Git(directory: tempRoot).run(["clone", originURL.path, repoURL.path])
        let repoGit = Git(directory: repoURL)
        try repoGit.run(["config", "user.name", "Test"])
        try repoGit.run(["config", "user.email", "test@example.com"])
        try Data("readme".utf8).write(to: repoURL.appendingPathComponent("README.md"))
        try repoGit.run(["add", "README.md"])
        try repoGit.run(["commit", "--quiet", "-m", "Initial"])
        try repoGit.run(["push", "--quiet", "origin", "HEAD"])

        let totals = RunTotals(
            commit: "3333333",
            date: Date(timeIntervalSince1970: 1_796_000_000),
            tests: TestCounts(total: 3, failed: 1, skipped: 0),
            files: []
        )
        let reportMarker = "built-report-with-failing-tests"
        try Data("<html><body>\(reportMarker)</body></html>".utf8)
            .write(to: siteURL.appendingPathComponent("index.html"))
        try totals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        let options = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--pages-branch", "gh-pages",
            "--title", "Covane",
            "--commit", "3333333",
            "--subject", "Failing test run",
            "--tests-outcome", "failure",
            "--report-outcome", "success",
        ])
        let message = try Publisher(options: options, directory: repoURL).publish()
        #expect(message == "Published 3333333 on gh-pages")

        try repoGit.run(["fetch", "--quiet", "origin", "refs/heads/gh-pages"])
        let publishedIndex = try repoGit.run(["show", "FETCH_HEAD:tests/3333333/index.html"])
        #expect(publishedIndex.contains(reportMarker))
        let publishedTotalsJSON = try repoGit.run(["show", "FETCH_HEAD:tests/3333333/totals.json"])
        let publishedTotals = try RunTotals(json: Data(publishedTotalsJSON.utf8))
        #expect(publishedTotals.unavailable == nil)
        #expect(publishedTotals.tests == TestCounts(total: 3, failed: 1, skipped: 0))
    }

    @Test(arguments: [
        (["--output", "published-site"], "publish --output is not yet supported"),
        (
            ["--pages-branch", "gh-pages", "--output", "published-site"],
            "publish --output is not yet supported"
        ),
        (["--pages-ref", "refs/covane/pages"], "publish --pages-ref requires a branch ref"),
        (
            ["--pages-branch", "gh-pages", "--remote", "upstream"],
            "publish --remote upstream is not yet supported"
        ),
    ])
    func publisherRejectsUnsupportedPublishFlags(
        extra: [String], expectedMessage: String
    ) throws {
        let options = try PublishOptions(
            arguments: ["--site", "site", "--commit", "1111111", "--subject", "Test"] + extra)
        let error = #expect(throws: CommandError.self) {
            try Publisher(options: options).publish()
        }
        #expect(error?.message.contains(expectedMessage) == true)
    }
}
