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

        let worktree = try PagesWorktree.open(branch: "gh-pages", repository: repoGit)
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

        let first = try PagesWorktree.open(branch: "gh-pages", repository: repoGit)
        try Data("v1".utf8).write(to: first.directory.appendingPathComponent("index.html"))
        #expect(try first.commitEverything(message: "Initial pages"))
        try first.push()
        first.close()

        let second = try PagesWorktree.open(branch: "gh-pages", repository: repoGit)
        defer { second.close() }
        #expect(try !second.commitEverything(message: "Nothing"))

        try Data("dirty".utf8).write(to: second.directory.appendingPathComponent("scratch.txt"))
        try second.resetToRemoteTip()
        #expect(
            !FileManager.default.fileExists(
                atPath: second.directory.appendingPathComponent("scratch.txt").path))
    }

}
