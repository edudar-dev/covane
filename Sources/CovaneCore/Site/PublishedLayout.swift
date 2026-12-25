import Foundation

/// Where and how a branch of published runs is laid out (DECISIONS.md D9). Decisions only;
/// the command does the file and git work.
public enum PublishedLayout {
    /// The folder of the branch that holds one subfolder per run.
    public static let runsFolder = "tests"
    /// How many characters of a commit name its run folder, as the report's headline
    /// shows it.
    public static let shortCommitLength = 7
    /// How many runs `covane publish` keeps unless told otherwise.
    public static let defaultRunsToKeep = 100

    private static let sha1CommitLength = 40
    private static let sha256CommitLength = 64

    /// The folder name of a run.
    ///
    /// Full-length hexadecimal SHAs (40 or 64 hex digits) are shortened to
    /// `shortCommitLength` characters; any other safe single path segment
    /// (`[A-Za-z0-9._-]`, non-empty, not starting with `.`) is kept as-is.
    /// - Throws: `PublishError.notACommit` when the identifier is empty, starts with `.`,
    ///   or contains unsafe path characters.
    public static func runFolder(forCommit commit: String) throws -> String {
        guard !commit.isEmpty, !commit.hasPrefix("."),
            commit.allSatisfy({
                $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "." || $0 == "_" || $0 == "-")
            })
        else {
            throw PublishError.notACommit(commit)
        }
        if (commit.count == sha1CommitLength || commit.count == sha256CommitLength),
            commit.allSatisfy(\.isHexDigit)
        {
            return String(commit.prefix(shortCommitLength))
        }
        return commit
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
            "\"\(text)\" is not a valid run ID: it must be non-empty, not start with \".\", "
                + "and contain only ASCII letters, digits, \".\", \"_\", or \"-\"."
        }
    }
}

/// A step outcome as GitHub Actions names it (`steps.<id>.outcome`).
public enum ActionOutcome: String, Sendable, Equatable, CaseIterable {
    case success, failure, skipped, cancelled
}

/// Why a run has no coverage page, from the outcomes GitHub Actions gives its steps.
public enum UnavailableReason {
    /// Names what failed, never where, since the page is public. Nil when the report can
    /// be published: tests ran (succeeded or failed) and the report succeeded.
    public static func forOutcomes(tests: ActionOutcome, report: ActionOutcome) -> String? {
        if tests == .failure {
            return report == .success ? nil : "The package tests failed"
        }
        if tests != .success { return "The package tests did not run" }
        if report != .success { return "The coverage report could not be built" }
        return nil
    }
}

/// The site's front page: it sends the visitor to the newest run.
public struct RootRedirectPage: Sendable {
    private let title: String
    private let latestRunFolder: String
    private let icon: ReportIcon?

    public init(title: String, latestRunFolder: String, icon: ReportIcon? = nil) {
        self.title = title
        self.latestRunFolder = latestRunFolder
        self.icon = icon
    }

    public var html: String {
        TemplateRenderer.embedded.renderEmbedded(
            "root-redirect",
            with: [
                "title": .string(title),
                "icon": icon.map { .string($0.dataURL) } ?? .bool(false),
                "targetURL": .string("\(PublishedLayout.runsFolder)/\(latestRunFolder)/index.html"),
            ]
        )
    }
}
