import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct CIRunURLCLITests {
    @Test func unavailableCommandInfersRunURLFromEnvironmentWhenOmitted() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-unavailable-run-url-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let output = root.appendingPathComponent("site")
        var env = ProcessInfo.processInfo.environment
        env["GITHUB_SERVER_URL"] = "https://github.com"
        env["GITHUB_REPOSITORY"] = "edudar/covane"
        env["GITHUB_RUN_ID"] = "777"
        env.removeValue(forKey: "CI_JOB_URL")

        let result = try runCovane(
            ["unavailable", "--output", output.path, "--reason", "Tests failed"],
            in: root,
            environment: env
        )
        #expect(result.status == 0)

        let html = try String(
            contentsOf: output.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(html.contains("https://github.com/edudar/covane/actions/runs/777"))
    }

    @Test func unavailableCommandPrefersExplicitRunURLOverEnvironment() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-unavailable-explicit-url-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let output = root.appendingPathComponent("site")
        var env = ProcessInfo.processInfo.environment
        env["GITHUB_SERVER_URL"] = "https://github.com"
        env["GITHUB_REPOSITORY"] = "edudar/covane"
        env["GITHUB_RUN_ID"] = "777"

        let result = try runCovane(
            [
                "unavailable", "--output", output.path, "--reason", "Tests failed",
                "--run-url", "https://ci.example/override",
            ],
            in: root,
            environment: env
        )
        #expect(result.status == 0)

        let html = try String(
            contentsOf: output.appendingPathComponent("index.html"), encoding: .utf8)
        #expect(html.contains("https://ci.example/override"))
        #expect(!html.contains("https://github.com/edudar/covane/actions/runs/777"))
    }

    @Test func publisherInfersRunURLFromEnvironmentWhenOmitted() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publish-run-url-\(UUID().uuidString)")
        let originURL = root.appendingPathComponent("origin.git")
        let repoURL = root.appendingPathComponent("repo")
        let siteURL = root.appendingPathComponent("site")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try Git().run(["init", "--bare", originURL.path])
        try Git().run(["clone", originURL.path, repoURL.path])
        let repoGit = Git(directory: repoURL)
        try repoGit.run(["config", "user.name", "Covane Test"])
        try repoGit.run(["config", "user.email", "test@example.com"])
        try Data("seed\n".utf8).write(to: repoURL.appendingPathComponent("README.md"))
        try repoGit.run(["add", "README.md"])
        try repoGit.run(["commit", "-m", "Initial commit"])
        try repoGit.run(["push", "-u", "origin", "HEAD"])

        let options = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--pages-branch", "gh-pages",
            "--commit", "1111111",
            "--subject", "Failed tests",
            "--tests-outcome", "failure",
            "--report-outcome", "skipped",
        ])
        _ = try Publisher(
            options: options,
            directory: repoURL,
            environment: ["CI_JOB_URL": "https://gitlab.com/org/repo/-/jobs/888"]
        ).publish()

        try repoGit.run(["fetch", "--quiet", "origin", "refs/heads/gh-pages"])
        let pageHTML = try repoGit.run(["show", "FETCH_HEAD:tests/1111111/index.html"])
        #expect(pageHTML.contains("https://gitlab.com/org/repo/-/jobs/888"))
    }

    private func runCovane(
        _ arguments: [String],
        in directory: URL,
        environment: [String: String]
    ) throws -> (status: Int32, stderr: String) {
        let executable = try #require(findCovaneExecutable())
        let process = Process()
        process.executableURL = executable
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
