import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct PublisherTests {
    @Test func publisherPublishesSiteAndUnavailableRunToPagesBranch() throws {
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

        let unavailableOptions = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--pages-branch", "gh-pages",
            "--title", "Covane",
            "--commit", "2222222",
            "--subject", "Failed tests",
            "--tests-outcome", "failure",
            "--report-outcome", "skipped",
        ])
        let unavailableMessage = try Publisher(options: unavailableOptions, directory: repoURL)
            .publish()
        #expect(unavailableMessage == "Published 2222222 on gh-pages")

        try repoGit.run(["fetch", "--quiet", "origin", "refs/heads/gh-pages"])
        let history = try repoGit.run(["show", "FETCH_HEAD:tests/index.html"])
        #expect(history.contains("1111111"))
        #expect(history.contains("2222222"))
    }

}
