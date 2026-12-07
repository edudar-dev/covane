import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct PagesWorktreeTests {
    @Test func pagesWorktreeCreatesOrphanBranchPushesAndCleansUp() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-worktree-orphan-\(UUID().uuidString)")
        let originURL = tempRoot.appendingPathComponent("origin.git")
        let repoURL = tempRoot.appendingPathComponent("repo")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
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

        let worktree = try PagesWorktree.open(ref: GitRef("gh-pages"), repository: repoGit)
        try Data("hello".utf8).write(to: worktree.directory.appendingPathComponent("index.html"))
        let committed = try worktree.commitEverything(message: "Publish test")
        #expect(committed)
        try worktree.push()
        worktree.close()

        let remoteBranches = try repoGit.run([
            "ls-remote", "--heads", "origin", "refs/heads/gh-pages",
        ])
        #expect(!remoteBranches.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: worktree.directory.path))
    }

    @Test func pagesWorktreeDetectsNoOpCommitAndResetsToRemoteTip() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-worktree-reset-\(UUID().uuidString)")
        let originURL = tempRoot.appendingPathComponent("origin.git")
        let repoURL = tempRoot.appendingPathComponent("repo")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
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

        let first = try PagesWorktree.open(ref: GitRef("gh-pages"), repository: repoGit)
        try Data("v1".utf8).write(to: first.directory.appendingPathComponent("index.html"))
        #expect(try first.commitEverything(message: "Initial pages"))
        try first.push()
        first.close()

        let second = try PagesWorktree.open(ref: GitRef("gh-pages"), repository: repoGit)
        defer { second.close() }
        #expect(try !second.commitEverything(message: "Nothing"))

        try Data("dirty".utf8).write(to: second.directory.appendingPathComponent("scratch.txt"))
        try second.resetToRemoteTip()
        #expect(
            !FileManager.default.fileExists(
                atPath: second.directory.appendingPathComponent("scratch.txt").path))
    }

    @Test func pagesWorktreeSupportsCustomRefNonOriginRemoteAndAuthorFallback() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-worktree-custom-ref-\(UUID().uuidString)")
        let remoteURL = tempRoot.appendingPathComponent("remote.git")
        let repoURL = tempRoot.appendingPathComponent("repo")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Git(directory: tempRoot).run(["init", "--bare", remoteURL.path])
        try Git(directory: tempRoot).run(["clone", remoteURL.path, repoURL.path])
        let repoGit = Git(directory: repoURL)
        try repoGit.run(["config", "user.name", "Setup"])
        try repoGit.run(["config", "user.email", "setup@example.com"])
        try Data("readme".utf8).write(to: repoURL.appendingPathComponent("README.md"))
        try repoGit.run(["add", "README.md"])
        try repoGit.run(["commit", "--quiet", "-m", "Initial"])
        try repoGit.run(["remote", "rename", "origin", "mirror"])
        try repoGit.run(["push", "--quiet", "mirror", "HEAD"])
        try repoGit.run(["config", "--unset", "user.name"])
        try repoGit.run(["config", "--unset", "user.email"])

        var isolatedEnv = ProcessInfo.processInfo.environment
        isolatedEnv["GIT_CONFIG_GLOBAL"] = "/dev/null"
        isolatedEnv["GIT_CONFIG_NOSYSTEM"] = "1"
        let isolatedGit = Git(directory: repoURL, environment: isolatedEnv)

        let customRef = try GitRef("refs/covane/pages")
        let worktree = try PagesWorktree.open(
            ref: customRef, remote: "mirror", repository: isolatedGit)
        try Data("hello".utf8).write(to: worktree.directory.appendingPathComponent("index.html"))
        let committed = try worktree.commitEverything(
            message: "Publish custom ref", environment: [:])
        #expect(committed)
        try worktree.push()
        worktree.close()

        let remoteRefs = try repoGit.run(["ls-remote", "mirror", "refs/covane/pages"])
        #expect(remoteRefs.contains("refs/covane/pages"))

        let author = try repoGit.run([
            "log", "-1", "--format=%an <%ae>",
            remoteRefs.split(separator: "\t").first.map(String.init) ?? "",
        ]).trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(author == "Covane <covane@covane.edudar.dev>")
    }

    @Test func pagesWorktreeUsesFallbackAuthorWhenOnlyGitAuthorNameIsSetInEnvironment() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-worktree-partial-env-\(UUID().uuidString)")
        let remoteURL = tempRoot.appendingPathComponent("remote.git")
        let repoURL = tempRoot.appendingPathComponent("repo")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Git(directory: tempRoot).run(["init", "--bare", remoteURL.path])
        try Git(directory: tempRoot).run(["clone", remoteURL.path, repoURL.path])
        let repoGit = Git(directory: repoURL)
        try repoGit.run(["config", "user.name", "Setup"])
        try repoGit.run(["config", "user.email", "setup@example.com"])
        try Data("readme".utf8).write(to: repoURL.appendingPathComponent("README.md"))
        try repoGit.run(["add", "README.md"])
        try repoGit.run(["commit", "--quiet", "-m", "Initial"])
        try repoGit.run(["push", "--quiet", "origin", "HEAD"])
        try repoGit.run(["config", "--unset", "user.name"])
        try repoGit.run(["config", "--unset", "user.email"])

        var partialEnv = ProcessInfo.processInfo.environment
        partialEnv["GIT_CONFIG_GLOBAL"] = "/dev/null"
        partialEnv["GIT_CONFIG_NOSYSTEM"] = "1"
        partialEnv["GIT_AUTHOR_NAME"] = "Partial Only"
        partialEnv.removeValue(forKey: "GIT_AUTHOR_EMAIL")
        partialEnv.removeValue(forKey: "GIT_COMMITTER_NAME")
        partialEnv.removeValue(forKey: "GIT_COMMITTER_EMAIL")
        partialEnv.removeValue(forKey: "GITHUB_ACTIONS")
        partialEnv.removeValue(forKey: "GITLAB_CI")
        let isolatedGit = Git(directory: repoURL, environment: partialEnv)

        let worktree = try PagesWorktree.open(ref: GitRef("gh-pages"), repository: isolatedGit)
        try Data("hello".utf8).write(to: worktree.directory.appendingPathComponent("index.html"))
        let committed = try worktree.commitEverything(
            message: "Publish with partial env", environment: partialEnv)
        #expect(committed)
        try worktree.push()
        worktree.close()

        let remoteRefs = try repoGit.run(["ls-remote", "origin", "refs/heads/gh-pages"])
        let tip = remoteRefs.split(separator: "\t").first.map(String.init) ?? ""
        let author = try repoGit.run(["log", "-1", "--format=%an <%ae>", tip])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(author == "Covane <covane@covane.edudar.dev>")
    }
}
