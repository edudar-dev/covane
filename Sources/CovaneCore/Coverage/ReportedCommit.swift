import Foundation

/// The commit and subject a report records: what the options name, and for the rest the
/// repository's HEAD (DECISIONS.md D7).
public struct ReportedCommit: Sendable, Equatable {
    public let commit: String?
    public let subject: String?
    /// Says what was left out and why, when HEAD was needed and couldn't be read.
    public let omissionNote: String?

    /// - Parameters:
    ///   - commit: the commit named, recorded as given; nil takes HEAD's, shortened as
    ///     published runs record it.
    ///   - subject: the subject named; nil takes HEAD's first message line, if it has one.
    ///   - runGit: runs `git` with the arguments and returns its standard output. Not
    ///     called when both are named. What it throws leaves out what HEAD would have
    ///     given and is reported in `omissionNote`.
    public init(commit: String?, subject: String?, runGit: ([String]) throws -> String) {
        var head: (commit: String, subject: String?)?
        var omissionNote: String?
        if commit == nil || subject == nil {
            do {
                head = try Self.head(fromLog: runGit(Self.headLogArguments))
            } catch {
                let omitted = [commit == nil ? "commit" : nil, subject == nil ? "subject" : nil]
                    .compactMap { $0 }.joined(separator: " and ")
                omissionNote = "left out the \(omitted), since git can't read HEAD here: \(error)"
            }
        }
        self.commit = commit ?? head?.commit
        self.subject = subject ?? head?.subject
        self.omissionNote = omissionNote
    }

    /// One `log` call, so both come from the same commit and a repository without one
    /// says so in words. Without `--no-show-signature` a user's `log.showSignature`
    /// would put signature checks ahead of the hash.
    private static let headLogArguments = ["log", "-1", "--no-show-signature", "--format=%H%n%s"]

    private static func head(fromLog log: String) throws -> (commit: String, subject: String?) {
        let lines =
            log
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
        let subject = lines.dropFirst().first?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (
            try PublishedLayout.runFolder(forCommit: String(lines[0])),
            subject.flatMap { $0.isEmpty ? nil : $0 }
        )
    }
}
