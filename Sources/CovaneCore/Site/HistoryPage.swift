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

/// Coverage history above the published runs (DECISIONS.md D7), newest first.
public struct HistoryPage: Sendable {
    /// The stylesheet's name; it sits beside the page.
    public static let stylesheetPath = SiteStylesheet.fileName

    /// - Parameters:
    ///   - title: the project's name, shown as given.
    ///   - runs: in any order; each run's report is `<folder>/index.html` beside the page.
    /// - Throws: `HistoryPageError.noRuns` when `runs` is empty, since there is nothing
    ///   to display.
    public init(
        title: String, runs: [HistoryRun], icon: ReportIcon? = nil,
        thresholds: CoverageThresholds = .defaults
    ) throws {
        guard !runs.isEmpty else { throw HistoryPageError.noRuns }
        self.thresholds = thresholds
        self.title = title
        self.icon = icon
        self.newestFirst = runs.sorted {
            ($0.totals.date, $1.folder) > ($1.totals.date, $0.folder)
        }
    }

    private let thresholds: CoverageThresholds
    private let title: String
    private let icon: ReportIcon?
    private let newestFirst: [HistoryRun]

    /// The newest run, including unavailable runs.
    public var newestRunFolder: String { newestFirst[0].folder }

    /// The newest run with coverage (complete or partial), falling back to the newest run
    /// when no retained run has coverage (DECISIONS.md D7, D9).
    public var defaultCoverageRunFolder: String { defaultCoverageRun.folder }

    /// Metadata for the newest published run, written as `latest.json` beside History.
    public var latestRun: LatestRun {
        let newest = newestFirst[0]
        return LatestRun(
            folder: newest.folder,
            commit: newest.totals.commit.map {
                String($0.prefix(PublishedLayout.shortCommitLength))
            },
            unavailable: newest.totals.unavailable)
    }

    private var defaultCoverageRun: HistoryRun {
        newestFirst.first { $0.totals.hasCoverage } ?? newestFirst[0]
    }

    private var defaultTestsRun: HistoryRun? {
        if let withResults = newestFirst.first(where: { $0.totals.hasTestResults }) {
            return withResults
        }
        if defaultCoverageRun.totals.hasTestsPage == true {
            return defaultCoverageRun
        }
        return newestFirst[0].totals.hasTestsPage == true ? newestFirst[0] : nil
    }

    public var html: String {
        let coverageRun = defaultCoverageRun
        let testsRun = defaultTestsRun
        let header = SiteHeader(
            title: title, currentTab: .history, hasTestsPage: testsRun != nil,
            rootPath: String(Self.reportLink(coverageRun).dropLast(IndexPage.sitePath.count)),
            testsHref: testsRun.map(Self.testsLink),
            run: ReportHeader(historyPath: "../index.html", icon: icon))
        let optionalColumns = recordedOptionalColumns
        let trend = CoverageTrend(oldestFirst: newestFirst.reversed().map(\.totals))
        return TemplateRenderer.embedded.renderEmbeddedPage(
            "history",
            with: [
                "pageTitle": .string(header.pageTitle),
                "stylesheetHref": .string(Self.stylesheetPath),
                "bodyClass": .string("history-page"),
                "header": header.templateValue,
                "scripts": .array([
                    .string(EmbeddedWebAssets.Scripts.localDates),
                    .string(EmbeddedWebAssets.Scripts.historyFlags),
                    .string(EmbeddedWebAssets.Scripts.historySelection),
                    .string(EmbeddedWebAssets.Scripts.historyDateLabels),
                    .string(SeriesRescaling.script),
                ]),
                "trendChart": .string(trend.chart),
                "legendToggles": .array(Self.legendToggleValues(optionalColumns)),
                "optionalColumns": .array(Self.optionalColumnValues(optionalColumns)),
                "hasTestsColumn": .bool(hasTestsColumn),
                "rows": .array(rowValues(optionalColumns: optionalColumns)),
            ]
        )
    }

    /// Keys each recorded series, and the no-data marker, to its colour in the chart. A
    /// series' key is a checkbox, which the stylesheet reads to hide it without a script.
    private static func legendToggleValues(_ optionalColumns: [MetricColumn]) -> [TemplateValue] {
        let linesToggle: TemplateValue = ["name": "lines", "label": "Lines"]
        return [linesToggle] + optionalColumnValues(optionalColumns)
    }

    private static func optionalColumnValues(_ optionalColumns: [MetricColumn]) -> [TemplateValue] {
        optionalColumns.map {
            ["name": .string($0.rawValue), "label": .string($0.label)]
        }
    }

    /// Relative to the page, with the folder's name encoded so any name stays one link.
    private static func reportLink(_ run: HistoryRun) -> String {
        "\(encodedFolder(run.folder))/\(IndexPage.sitePath)"
    }

    private static func testsLink(_ run: HistoryRun) -> String {
        "\(encodedFolder(run.folder))/\(TestsPage.sitePath)"
    }

    private static func encodedFolder(_ folder: String) -> String {
        folder.addingPercentEncoding(withAllowedCharacters: folderCharacters) ?? folder
    }

    /// Unreserved characters only: `#`, `?`, `%` and spaces in a name must not end the path.
    private static let folderCharacters = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")

    /// The optional metrics any run recorded, which the table and legend show.
    private enum MetricColumn: String {
        case regions
        case branches
        case conditions

        var label: String {
            switch self {
            case .regions: "Regions"
            case .branches: "Branches"
            case .conditions: "Conditions"
            }
        }

        func value(in totals: RunTotals) -> RunTotals.Lines? {
            switch self {
            case .regions: totals.regions
            case .branches: totals.branches
            case .conditions: totals.conditions
            }
        }
    }

    private var recordedOptionalColumns: [MetricColumn] {
        let candidates: [MetricColumn] = [.regions, .branches, .conditions]
        return candidates.filter { column in
            newestFirst.contains { column.value(in: $0.totals) != nil }
        }
    }

    private var hasTestsColumn: Bool {
        newestFirst.contains {
            $0.totals.tests != nil || !($0.totals.testGroups ?? []).isEmpty
        }
    }

    /// A run without coverage can still have test results, so the reason only covers
    /// Tests when no test case ran.
    private func reasonSpan(_ totals: RunTotals, optionalColumns: [MetricColumn]) -> Int {
        1 + optionalColumns.count + (coversTests(totals) ? 1 : 0)
    }

    private func coversTests(_ totals: RunTotals) -> Bool {
        hasTestsColumn && (totals.tests?.total ?? 0) == 0
    }

    private func rowValues(optionalColumns: [MetricColumn]) -> [TemplateValue] {
        newestFirst.enumerated().map { index, run in
            let previous = newestFirst.dropFirst(index + 1).first { $0.totals.hasCompleteCoverage }
            return rowValue(run, previous: previous?.totals, optionalColumns: optionalColumns)
        }
    }

    private func rowValue(
        _ run: HistoryRun, previous: RunTotals?, optionalColumns: [MetricColumn]
    ) -> TemplateValue {
        let totals = run.totals
        let isIncomplete = totals.incompleteCoverage == true
        let optionalMetrics = optionalColumns.map { column in
            let count = totals.unavailable == nil ? column.value(in: totals) : nil
            let before = previous.flatMap { column.value(in: $0) }
            return TemplateValue.object([
                "name": .string(column.rawValue),
                "metric": metricValue(count, before: before, isIncomplete: isIncomplete),
            ])
        }
        let iso = totals.date.formatted(.iso8601)
        let shown = iso.prefix(Self.shownDateLength).replacingOccurrences(of: "T", with: " ")
        var fields: [String: TemplateValue] = [
            "reportLink": .string(Self.reportLink(run)),
            "folder": .string(run.folder),
            "subject": .string(totals.subject ?? ""),
            "optionalMetrics": .array(optionalMetrics),
            "tests": Self.testsCellValue(for: run),
            "dateISO": .string(iso),
            "dateShown": .string(shown),
        ]
        if let reason = totals.unavailable {
            fields["unavailableReason"] = .string(reason)
            fields["unavailableSpan"] = .string(
                String(reasonSpan(totals, optionalColumns: optionalColumns)))
            fields["coversTests"] = .bool(coversTests(totals))
        } else {
            fields["lines"] = metricValue(
                totals.lines, before: previous?.lines, isIncomplete: isIncomplete)
            if isIncomplete {
                fields["partialNote"] = .string("Tests failed: partial coverage")
            }
        }
        return .object(fields)
    }

    private func metricValue(
        _ count: RunTotals.Lines?, before: RunTotals.Lines?, isIncomplete: Bool = false
    ) -> TemplateValue {
        guard let count else { return .bool(false) }
        let summary = LineSummary(count: count.total, covered: count.covered)
        var fields: [String: TemplateValue] = [
            "percentTier": .string(summary.tier(using: thresholds).rawValue),
            "percentText": .string(summary.percentText),
        ]
        if isIncomplete {
            fields["change"] = .object([
                "styleName": .string("partial"),
                "text": .string("partial"),
                "title": .string("Tests failed: coverage may be incomplete"),
            ])
        } else if let before {
            let previous = LineSummary(count: before.total, covered: before.covered)
            let change = CoverageChange.points(summary.percent - previous.percent)
            fields["change"] = .object([
                "styleName": .string(change.styleName),
                "text": .string(change.text),
            ])
        }
        return .object(fields)
    }

    private static func testsCellValue(for run: HistoryRun) -> TemplateValue {
        let totals = run.totals
        let items: [TemplateValue]
        if let groups = totals.testGroups, !groups.isEmpty {
            items = groups.enumerated().map { index, group in
                .object([
                    "hasNext": .bool(index < groups.count - 1),
                    "text": .string(
                        "\(group.label ?? "tests") \(groupingDigits(group.counts.total))"),
                    "failed": .bool(group.counts.failed > 0),
                ])
            }
        } else if let tests = totals.tests {
            let failed = tests.failed > 0
            let text =
                failed
                ? "\(groupingDigits(tests.total)) (\(groupingDigits(tests.failed)) failed)"
                : groupingDigits(tests.total)
            items = [
                .object([
                    "hasNext": .bool(false),
                    "text": .string(text),
                    "failed": .bool(failed),
                ])
            ]
        } else {
            return .bool(false)
        }
        return .object([
            "link": totals.hasTestsPage == true ? .string(testsLink(run)) : .bool(false),
            "items": .array(items),
        ])
    }

    /// `2026-12-01T08:30`: up to the minute.
    private static let shownDateLength = 16
}
