import Foundation

/// One published run: the folder it sits in (the commit's short hash) and its numbers.
public struct HistoryRun: Sendable, Equatable {
    public let folder: String
    public let totals: RunTotals

    public init(folder: String, totals: RunTotals) {
        self.folder = folder
        self.totals = totals
    }
}

public enum HistoryPageError: Error, Equatable {
    case noRuns
}

/// The page above the published runs (DESIGN.md D7): it redirects to the newest run's
/// report and lists every run, newest first, so earlier ones stay reachable.
public struct HistoryPage: Sendable {
    /// The stylesheet's name; it sits beside the page.
    public static let stylesheetPath = SiteStylesheet.fileName

    /// - Parameters:
    ///   - title: the project's name, shown as given.
    ///   - runs: in any order; each run's report is `<folder>/index.html` beside the page.
    /// - Throws: `HistoryPageError.noRuns` when `runs` is empty, since there is nothing
    ///   to redirect to.
    public init(title: String, runs: [HistoryRun]) throws {
        guard !runs.isEmpty else { throw HistoryPageError.noRuns }
        self.title = title
        self.newestFirst = runs.sorted {
            ($0.totals.date, $1.folder) > ($1.totals.date, $0.folder)
        }
    }

    private let title: String
    private let newestFirst: [HistoryRun]

    public var html: String {
        """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="refresh" content="0; url=\(Self.reportLink(newestFirst[0]))">
        <title>History · \(escapingHTML(title))</title>
        <link rel="stylesheet" href="\(Self.stylesheetPath)">
        </head>
        <body class="history-page">
        <header class="page-header">
        <h1 class="site-title">\(escapingHTML(title))</h1>
        <p class="totals">\(groupingDigits(newestFirst.count)) \
        \(newestFirst.count == 1 ? "commit" : "commits"), newest first</p>
        </header>
        <main>
        <table class="history">
        <thead><tr><th>Commit</th><th>Date</th><th>Lines</th><th>Subject</th></tr></thead>
        <tbody>
        \(newestFirst.map(Self.rowMarkup).joined(separator: "\n"))
        </tbody>
        </table>
        </main>
        </body>
        </html>

        """
    }

    /// Relative to the page, with the folder's name encoded so any name stays one link.
    private static func reportLink(_ run: HistoryRun) -> String {
        let folder = run.folder.addingPercentEncoding(withAllowedCharacters: folderCharacters)
        return "\(folder ?? run.folder)/\(IndexPage.sitePath)"
    }

    /// Unreserved characters only: `#`, `?`, `%` and spaces in a name must not end the path.
    private static let folderCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    private static func rowMarkup(_ run: HistoryRun) -> String {
        let subject = escapingHTML(run.totals.subject ?? "")
        return #"<tr><td class="commit"><a href="\#(escapingHTML(reportLink(run)))">"#
            + "\(escapingHTML(run.folder))</a></td>"
            + #"<td class="date">\#(dateMarkup(run.totals.date))</td>"#
            + #"<td class="lines">\#(linesMarkup(run.totals))</td>"#
            + #"<td class="subject">\#(subject)</td></tr>"#
    }

    /// The line coverage, or the reason a run has none.
    private static func linesMarkup(_ totals: RunTotals) -> String {
        if let reason = totals.unavailable {
            return #"<span class="unavailable">\#(escapingHTML(reason))</span>"#
        }
        let lines = LineSummary(count: totals.lines.total, covered: totals.lines.covered)
        return #"<span class="percent \#(lines.tier.rawValue)">\#(lines.percentText)</span>"#
    }

    /// The machine-readable date with a short text beside it, `2026-12-01 08:30 UTC`.
    private static func dateMarkup(_ date: Date) -> String {
        let iso = date.formatted(.iso8601)
        let shown = iso.prefix(shownDateLength).replacingOccurrences(of: "T", with: " ")
        return #"<time datetime="\#(iso)">\#(shown) UTC</time>"#
    }

    /// `2026-12-01T08:30`: up to the minute.
    private static let shownDateLength = 16
}
