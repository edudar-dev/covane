import Foundation

/// The job summary of a run whose report could not be built: the reason, and whatever
/// test counts there are.
public struct UnavailableJobSummary: Sendable {
    private let reason: String
    private let tests: TestCounts?
    private let testGroups: [RunTotals.TestGroup]
    private let commit: String?

    /// - Parameters:
    ///   - reason: the message of the error that stopped the report. Untrusted text.
    ///   - checkoutFolders: every absolute name of the folder the command ran in, which is
    ///     left out of the paths the reason names.
    public init(
        reason: String, tests: TestCounts?, testGroups: [RunTotals.TestGroup] = [],
        commit: String?, checkoutFolders: [String]
    ) {
        let relative = checkoutFolders.reduce(reason, Self.leavingOut)
        self.reason = SecretRedactor.redact(relative)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .replacingOccurrences(of: "<", with: "&lt;")
        self.tests = tests
        self.testGroups = testGroups
        self.commit = commit
    }

    /// Only whole paths count: not a sibling folder that shares the name, nor the same
    /// name deeper in another path (`/tmp/kit` inside `/private/tmp/kit`). A root folder
    /// is kept, since leaving it out would rewrite every separator.
    private static func leavingOut(_ text: String, folder: String) -> String {
        guard !folder.hasSuffix("/"), !folder.hasSuffix("\\") else { return text }
        let start = #"(?<![\p{L}\p{N}_./\\-])"# + NSRegularExpression.escapedPattern(for: folder)
        let end = #"(?![\p{L}\p{N}_-]|\.[\p{L}\p{N}])"#
        return
            text
            .replacingOccurrences(
                of: start + #"[/\\]"#, with: "", options: .regularExpression
            )
            .replacingOccurrences(of: start + end, with: ".", options: .regularExpression)
    }

    public var markdown: String {
        var lines = [
            JobSummary.heading(commit: commit), "", "**Coverage unavailable:** \(reason)",
        ]
        let testLines = JobSummary.testLines(tests, groups: testGroups)
        if !testLines.isEmpty {
            lines += [""] + testLines
        }
        return lines.joined(separator: "\n") + "\n"
    }
}
