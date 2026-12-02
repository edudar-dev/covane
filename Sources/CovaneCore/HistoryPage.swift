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

/// Coverage history above the published runs (DESIGN.md D7), newest first.
public struct HistoryPage: Sendable {
    /// The stylesheet's name; it sits beside the page.
    public static let stylesheetPath = SiteStylesheet.fileName

    /// - Parameters:
    ///   - title: the project's name, shown as given.
    ///   - runs: in any order; each run's report is `<folder>/index.html` beside the page.
    /// - Throws: `HistoryPageError.noRuns` when `runs` is empty, since there is nothing
    ///   to display.
    public init(title: String, runs: [HistoryRun]) throws {
        guard !runs.isEmpty else { throw HistoryPageError.noRuns }
        self.title = title
        self.newestFirst = runs.sorted {
            ($0.totals.date, $1.folder) > ($1.totals.date, $0.folder)
        }
    }

    private let title: String
    private let newestFirst: [HistoryRun]

    /// The newest run, including unavailable runs, for the site root redirect.
    public var newestRunFolder: String { newestFirst[0].folder }

    public var html: String {
        let latest = newestFirst[0]
        let header = SiteHeader(
            title: title, currentTab: .history, hasTestsPage: latest.totals.hasTestsPage == true,
            rootPath: String(Self.reportLink(latest).dropLast(IndexPage.sitePath.count)),
            run: ReportHeader(historyPath: "../index.html"))
        let regions = newestFirst.contains { $0.totals.regions != nil }
        let branches = newestFirst.contains { $0.totals.branches != nil }
        let conditions = newestFirst.contains { $0.totals.conditions != nil }
        let columns = Columns(regions: regions, branches: branches, conditions: conditions)
        let trend = CoverageTrend(runs: newestFirst.map(\.totals))
        return
            """
            <!doctype html>
            <html lang="en">
            <head>
            <meta charset="utf-8">
            <meta name="viewport" content="width=device-width, initial-scale=1">
            <title>History · \(escapingHTML(title))</title>
            <link rel="stylesheet" href="\(Self.stylesheetPath)">
            </head>
            <body class="history-page">
            <header class="page-header">
            \(header.html)
            </header>
            <main>
            <section class="history-chart" aria-label="Coverage trend">
            \(trend.chart)
            \(Self.legendMarkup(columns))
            </section>
            <table class="history">
            <thead><tr><th>Commit</th><th>Message</th><th>Lines</th>\(regions ? #"<th class="regions">Regions</th>"# : "")\(branches ? #"<th class="branches">Branches</th>"# : "")\(conditions ? #"<th class="conditions">Conditions</th>"# : "")<th class="date">Date</th></tr></thead>
            <tbody>
            \(rows(columns))
            </tbody>
            </table>
            </main>
            <script>\(Self.localDateScript)</script>
            <script>\(ChartTooltip.script)</script>
            <script>\(SeriesRescaling.script)</script>
            </body>
            </html>

            """
    }

    /// Keys each recorded series, and the no-data marker, to its colour in the chart. A
    /// series' key is a checkbox, which the stylesheet reads to hide it without a script.
    private static func legendMarkup(_ columns: Columns) -> String {
        var series = [("lines", "Lines")]
        if columns.regions { series.append(("regions", "Regions")) }
        if columns.branches { series.append(("branches", "Branches")) }
        if columns.conditions { series.append(("conditions", "Conditions")) }
        let toggles = series.map { name, label in
            #"<li><label><input type="checkbox" data-toggle="\#(name)" checked>"#
                + #"<span class="swatch trend-\#(name)-swatch"></span>\#(label)</label></li>"#
        }
        let noData = #"<li><span class="swatch no-data-swatch"></span>Grey marks: no data</li>"#
        return #"<ul class="trend-legend">\#(toggles.joined())\#(noData)</ul>"#
    }

    /// Relative to the page, with the folder's name encoded so any name stays one link.
    private static func reportLink(_ run: HistoryRun) -> String {
        let folder = run.folder.addingPercentEncoding(withAllowedCharacters: folderCharacters)
        return "\(folder ?? run.folder)/\(IndexPage.sitePath)"
    }

    /// Unreserved characters only: `#`, `?`, `%` and spaces in a name must not end the path.
    private static let folderCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    /// The optional metrics any run recorded, which the table and legend show.
    private struct Columns {
        let regions: Bool
        let branches: Bool
        let conditions: Bool
    }

    private func rows(_ columns: Columns) -> String {
        newestFirst.enumerated().map { index, run in
            let previous = newestFirst.dropFirst(index + 1).first { $0.totals.unavailable == nil }
            return rowMarkup(run, previous: previous?.totals, columns: columns)
        }.joined(separator: "\n")
    }

    private func rowMarkup(_ run: HistoryRun, previous: RunTotals?, columns: Columns) -> String {
        let totals = run.totals
        let subject = escapingHTML(totals.subject ?? "")
        var cells =
            #"<td class="commit"><a href="\#(escapingHTML(Self.reportLink(run)))">"#
            + "\(escapingHTML(run.folder))</a></td>"
            + #"<td class="subject">\#(subject)</td>"#
        if let reason = totals.unavailable {
            cells +=
                #"<td class="lines"><span class="unavailable">\#(escapingHTML(reason))</span></td>"#
        } else {
            cells +=
                #"<td class="lines">\#(Self.metricMarkup(totals.lines, before: previous?.lines))</td>"#
        }
        if columns.regions {
            cells +=
                #"<td class="regions">\#(Self.metricMarkup(totals.unavailable == nil ? totals.regions : nil, before: previous?.regions))</td>"#
        }
        if columns.branches {
            cells +=
                #"<td class="branches">\#(Self.metricMarkup(totals.unavailable == nil ? totals.branches : nil, before: previous?.branches))</td>"#
        }
        if columns.conditions {
            cells +=
                #"<td class="conditions">\#(Self.metricMarkup(totals.unavailable == nil ? totals.conditions : nil, before: previous?.conditions))</td>"#
        }
        return "<tr>\(cells)" + #"<td class="date">\#(Self.dateMarkup(totals.date))</td></tr>"#
    }

    private static func metricMarkup(_ count: RunTotals.Lines?, before: RunTotals.Lines?) -> String
    {
        guard let count else { return "—" }
        let summary = LineSummary(count: count.total, covered: count.covered)
        var text =
            #"<span class="percent \#(summary.tier.rawValue)">\#(summary.percentText)</span>"#
        if let before {
            let previous = LineSummary(count: before.total, covered: before.covered)
            let change = CoverageChange.points(summary.percent - previous.percent)
            text += #" <span class="change \#(change.styleName)">\#(change.text)</span>"#
        }
        return text
    }

    /// Rewrites each date in the viewer's time zone, which the build can't know. Without
    /// scripts the dates stay in UTC and say so.
    private static let localDateScript = """
        (() => {
          const two = number => String(number).padStart(2, "0");
          for (const time of document.querySelectorAll("time[datetime]")) {
            const date = new Date(time.dateTime);
            time.textContent = `${date.getFullYear()}-${two(date.getMonth() + 1)}-${two(date.getDate())} `
              + `${two(date.getHours())}:${two(date.getMinutes())}`;
          }
        })();
        """

    /// The machine-readable date with a short text beside it, `2026-12-01 08:30 UTC`.
    private static func dateMarkup(_ date: Date) -> String {
        let iso = date.formatted(.iso8601)
        let shown = iso.prefix(shownDateLength).replacingOccurrences(of: "T", with: " ")
        return #"<time datetime="\#(iso)">\#(shown) UTC</time>"#
    }

    /// `2026-12-01T08:30`: up to the minute.
    private static let shownDateLength = 16
}
