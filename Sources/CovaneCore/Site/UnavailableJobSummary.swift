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
        // Longest first: a shorter name can be the tail of a longer one.
        let longestFirst = checkoutFolders.sorted { $0.count > $1.count }
        let relative = longestFirst.reduce(reason) { text, folder in
            text.replacingOccurrences(of: folder + "/", with: "")
                .replacingOccurrences(of: folder + "\\", with: "")
                .replacingOccurrences(of: folder, with: ".")
        }
        self.reason = SecretRedactor.redact(relative)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .replacingOccurrences(of: "<", with: "&lt;")
        self.tests = tests
        self.testGroups = testGroups
        self.commit = commit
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
