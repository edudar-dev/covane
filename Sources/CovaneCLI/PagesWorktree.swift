import CovaneCore
import Foundation

/// A scratch checkout of the Pages ref in a temporary git worktree of the repository
/// the command runs in, so the user's working tree and branch are never touched and the
/// repository's own remote credentials are used (DECISIONS.md D9). A ref that doesn't
/// exist yet starts empty, as an orphan.
struct PagesWorktree {
    let directory: URL
    private let ref: GitRef
    private let remote: String
    private let repository: Git
    private let worktree: Git
    /// Set for a ref that doesn't exist yet: the commit lands on this local branch,
    /// which `close()` deletes again.
    private let orphanBranch: String?

    /// Checks out the remote ref's tip, or an empty tree when the remote has no such ref.
    /// - Throws: `GitError` when the remote can't be read or the worktree can't be made.
    static func open(
        ref: GitRef, remote: String = PublishOptions.defaultRemote, repository: Git
    ) throws -> PagesWorktree {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publish-\(UUID().uuidString)")
        let hasRef =
            try !repository.run(["ls-remote", remote, ref.fullRef])
            .isEmpty
        let worktree = Git(directory: directory, environment: repository.environment)
        if hasRef {
            try repository.run(["fetch", "--quiet", remote, ref.fullRef])
            try repository.run([
                "worktree", "add", "--quiet", "--detach", directory.path, "FETCH_HEAD",
            ])
            return PagesWorktree(
                directory: directory, ref: ref, remote: remote, repository: repository,
                worktree: worktree, orphanBranch: nil)
        }
        let orphanBranch = "covane-publish-\(UUID().uuidString)"
        try repository.run(
            ["worktree", "add", "--quiet", "--detach", "--no-checkout", directory.path])
        try worktree.run(["checkout", "--quiet", "--orphan", orphanBranch])
        try worktree.run(["rm", "--quiet", "-r", "--force", "--ignore-unmatch", "."])
        return PagesWorktree(
            directory: directory, ref: ref, remote: remote, repository: repository,
            worktree: worktree, orphanBranch: orphanBranch)
    }

    /// Discards everything in the worktree and checks out the remote ref's tip again,
    /// for a rebuild after another run pushed first.
    /// - Throws: `GitError`, including when the ref is still missing on the remote.
    func resetToRemoteTip() throws {
        try worktree.run(["fetch", "--quiet", remote, ref.fullRef])
        try worktree.run(["checkout", "--quiet", "--force", "--detach", "FETCH_HEAD"])
        try worktree.run(["clean", "--quiet", "-d", "--force", "-x"])
    }

    /// Commits everything in the worktree using the resolved `CommitAuthor`, without
    /// touching any git configuration, signing or hooks of the user's.
    /// - Returns: false, and commits nothing, when the tree equals the ref's.
    func commitEverything(
        message: String,
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> Bool {
        try worktree.run(["add", "--all"])
        if try worktree.run(["status", "--porcelain"]).isEmpty {
            return false
        }
        let gitConfigName = try? repository.run(["config", "user.name"])
        let gitConfigEmail = try? repository.run(["config", "user.email"])
        let author = CommitAuthor.resolve(
            environment: environment, gitConfigName: gitConfigName, gitConfigEmail: gitConfigEmail)
        try worktree.run(
            [
                "-c", "user.name=\(author.name)", "-c", "user.email=\(author.email)",
                "-c", "commit.gpgsign=false", "commit", "--quiet", "--no-verify", "-m", message,
            ],
            environment: [
                "GIT_AUTHOR_NAME": author.name,
                "GIT_AUTHOR_EMAIL": author.email,
                "GIT_COMMITTER_NAME": author.name,
                "GIT_COMMITTER_EMAIL": author.email,
            ])
        return true
    }

    /// - Throws: `GitError`, such as git's rejection when another run pushed first.
    func push() throws {
        try worktree.run(["push", "--quiet", remote, "HEAD:\(ref.fullRef)"])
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
            let message = SecretRedactor.redact(
                "covane: note: cannot remove the scratch worktree \(directory.path): \(error)\n")
            FileHandle.standardError.write(Data(message.utf8))
        }
    }
}
