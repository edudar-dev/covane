import Foundation

/// Where and how a branch of published runs is laid out (DESIGN.md D9). Decisions only;
/// the command does the file and git work.
public enum PublishedLayout {
    /// The folder of the branch that holds one subfolder per run.
    public static let runsFolder = "tests"
    /// How many characters of a commit name its run folder, as the report's headline
    /// shows it.
    public static let shortCommitLength = 7
    /// How many runs `covane publish` keeps unless told otherwise.
    public static let defaultRunsToKeep = 100

    /// The folder name of a commit's run.
    /// - Throws: `PublishError.notACommit` unless the text starts with at least
    ///   `shortCommitLength` hexadecimal digits, so a name can never point outside the
    ///   runs folder.
    public static func runFolder(forCommit commit: String) throws -> String {
        let name = commit.prefix(shortCommitLength)
        guard name.count == shortCommitLength, name.allSatisfy(\.isHexDigit) else {
            throw PublishError.notACommit(commit)
        }
        return String(name)
    }

    /// The run folders to remove so that `limit` runs stay: the one just published, whatever
    /// its date, and the newest of the others by date. Runs without coverage count like any
    /// other.
    public static func foldersToPrune(
        among runs: [HistoryRun], keeping limit: Int, publishing publishedFolder: String
    ) -> [String] {
        let others = runs.filter { $0.folder != publishedFolder }
        let newestFirst = others.sorted {
            ($0.totals.date, $1.folder) > ($1.totals.date, $0.folder)
        }
        return newestFirst.dropFirst(limit - 1).map(\.folder)
    }
}

public enum PublishError: Error, Equatable {
    case notACommit(String)
}

extension PublishError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .notACommit(let text):
            "\"\(text)\" is not a commit: it must start with at least "
                + "\(PublishedLayout.shortCommitLength) hexadecimal digits."
        }
    }
}

/// A step outcome as GitHub Actions names it (`steps.<id>.outcome`).
public enum ActionOutcome: String, Sendable, Equatable, CaseIterable {
    case success, failure, skipped, cancelled
}

/// Why a run has no coverage page, from the outcomes GitHub Actions gives its steps.
public enum UnavailableReason {
    /// Names what failed, never where, since the page is public. Nil when both steps
    /// succeeded and the report can be published.
    public static func forOutcomes(tests: ActionOutcome, report: ActionOutcome) -> String? {
        if tests == .failure { return "The package tests failed" }
        if tests != .success { return "The package tests did not run" }
        if report != .success { return "The coverage report could not be built" }
        return nil
    }
}

/// The site's front page: it sends the visitor to the newest run.
public struct RootRedirectPage: Sendable {
    private let title: String
    private let latestRunFolder: String

    public init(title: String, latestRunFolder: String) {
        self.title = title
        self.latestRunFolder = latestRunFolder
    }

    public var html: String {
        """
        <!doctype html>
        <meta charset="utf-8">
        <title>\(escapingHTML(title))</title>
        <meta http-equiv="refresh" content="0; url=\(PublishedLayout.runsFolder)/\(escapingHTML(latestRunFolder))/index.html">
        <a href="\(PublishedLayout.runsFolder)/\(escapingHTML(latestRunFolder))/index.html">Test and coverage reports</a>

        """
    }
}
