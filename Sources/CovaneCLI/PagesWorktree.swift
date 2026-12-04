import Foundation

/// A scratch checkout of the Pages branch in a temporary git worktree of the repository
/// the command runs in, so the user's working tree and branch are never touched and the
/// repository's own remote credentials are used (DESIGN.md D9). A branch that doesn't
/// exist yet starts empty, as an orphan.
struct PagesWorktree {
    private static let botName = "github-actions[bot]"
    private static let botEmail = "41898282+github-actions[bot]@users.noreply.github.com"

    let directory: URL
    private let branch: String
    private let repository: Git
    private let worktree: Git
    /// Set for a branch that doesn't exist yet: the commit lands on this local branch,
    /// which `close()` deletes again.
    private let orphanBranch: String?

    /// Checks out the remote branch's tip, or an empty tree when the remote has no such
    /// branch.
    /// - Throws: `GitError` when the remote can't be read or the worktree can't be made.
    static func open(branch: String, repository: Git) throws -> PagesWorktree {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publish-\(UUID().uuidString)")
        let hasBranch =
            try !repository.run(["ls-remote", "--heads", "origin", "refs/heads/\(branch)"])
            .isEmpty
        let worktree = Git(directory: directory)
        if hasBranch {
            try repository.run(["fetch", "--quiet", "origin", "refs/heads/\(branch)"])
            try repository.run([
                "worktree", "add", "--quiet", "--detach", directory.path, "FETCH_HEAD",
            ])
            return PagesWorktree(
                directory: directory, branch: branch, repository: repository, worktree: worktree,
                orphanBranch: nil)
        }
        let orphanBranch = "covane-publish-\(UUID().uuidString)"
        try repository.run(
            ["worktree", "add", "--quiet", "--detach", "--no-checkout", directory.path])
        try worktree.run(["checkout", "--quiet", "--orphan", orphanBranch])
        try worktree.run(["rm", "--quiet", "-r", "--force", "--ignore-unmatch", "."])
        return PagesWorktree(
            directory: directory, branch: branch, repository: repository, worktree: worktree,
            orphanBranch: orphanBranch)
    }

    /// Discards everything in the worktree and checks out the remote branch's tip again,
    /// for a rebuild after another run pushed first.
    /// - Throws: `GitError`, including when the branch is still missing on the remote.
    func resetToRemoteTip() throws {
        try worktree.run(["fetch", "--quiet", "origin", "refs/heads/\(branch)"])
        try worktree.run(["checkout", "--quiet", "--force", "--detach", "FETCH_HEAD"])
        try worktree.run(["clean", "--quiet", "-d", "--force", "-x"])
    }

    /// Commits everything in the worktree as the Actions bot, without touching any git
    /// configuration, signing or hooks of the user's.
    /// - Returns: false, and commits nothing, when the tree equals the branch's.
    func commitEverything(message: String) throws -> Bool {
        try worktree.run(["add", "--all"])
        if try worktree.run(["status", "--porcelain"]).isEmpty {
            return false
        }
        try worktree.run([
            "-c", "user.name=\(Self.botName)", "-c", "user.email=\(Self.botEmail)",
            "-c", "commit.gpgsign=false", "commit", "--quiet", "--no-verify", "-m", message,
        ])
        return true
    }

    /// - Throws: `GitError`, such as git's rejection when another run pushed first.
    func push() throws {
        try worktree.run(["push", "--quiet", "origin", "HEAD:refs/heads/\(branch)"])
    }

    /// Removes the worktree and its folder, and the local branch of an orphan start.
    /// Problems are reported on stderr, not thrown, so they can't hide the publishing
    /// outcome.
    func close() {
        do {
            try repository.run(["worktree", "remove", "--force", directory.path])
            try repository.run(["worktree", "prune"])
            if let orphanBranch, !(try repository.run(["branch", "--list", orphanBranch])).isEmpty {
                try repository.run(["branch", "--quiet", "-D", orphanBranch])
            }
        } catch {
            FileHandle.standardError.write(
                Data(
                    "covane: note: cannot remove the scratch worktree \(directory.path): \(error)\n"
                        .utf8))
        }
    }
}
