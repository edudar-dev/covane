import Foundation

/// The Markdown CI appends to the GitHub Actions job summary: test counts, total line
/// and region coverage and a row per module.
public struct JobSummary: Sendable {
    private let modules: [ModuleTotals]
    private let tests: TestCounts?
    private let testGroups: [RunTotals.TestGroup]
    private let commit: String?
    private let comparison: BaselineComparison?
    private let baselineNotice: String?
    private let incompleteCoverage: Bool

    /// - Parameters:
    ///   - baseline: an earlier run to compare with; with it, the total line and
    ///     the module table show the change since then.
    ///   - baselineNotice: an optional one-line note shown when loading the baseline failed.
    public init(
        files: [FileTotals], tests: TestCounts?, commit: String?, baseline: RunTotals? = nil,
        baselineNotice: String? = nil, testGroups: [RunTotals.TestGroup] = [],
        incompleteCoverage: Bool = false
    ) {
        self.incompleteCoverage = incompleteCoverage
        self.comparison = incompleteCoverage ? nil : baseline.map(BaselineComparison.init)
        self.baselineNotice = incompleteCoverage ? nil : baselineNotice
        self.modules = ModuleTotals.grouping(files)
        self.tests = tests
        self.testGroups = testGroups
        self.commit = commit
    }

    static func heading(commit: String?) -> String {
        commit.map { "### Coverage at \($0)" } ?? "### Coverage"
    }

    /// The run's test counts, then a line per group.
    static func testLines(_ tests: TestCounts?, groups: [RunTotals.TestGroup]) -> [String] {
        let total = tests.map {
            "**\($0.totalText)**: \(groupingDigits($0.passed)) passed, "
                + "\(groupingDigits($0.failed)) failed, \(groupingDigits($0.skipped)) skipped."
        }
        return (total.map { [$0] } ?? [])
            + groups.map { group in
                let counts = group.counts
                let label = (group.label ?? "Tests").replacingOccurrences(of: "\n", with: " ")
                return "- \(label): \(counts.passed) passed, \(counts.failed) failed, "
                    + "\(counts.skipped) skipped"
            }
    }

    public var markdown: String {
        let total = LineSummary(adding: modules.map(\.lines))
        var lines = [Self.heading(commit: commit), ""]
        if incompleteCoverage {
            lines += ["**Tests failed: coverage may be incomplete.**", ""]
        }
        if let baselineNotice, !baselineNotice.isEmpty {
            lines += ["Note: \(baselineNotice.replacingOccurrences(of: "\n", with: " "))", ""]
        }
        let testLines = Self.testLines(tests, groups: testGroups)
        // Without the blank line, Markdown runs the next line into the last of these.
        if !testLines.isEmpty {
            lines += testLines + [""]
        }
        let totalChange =
            comparison.map { ", \($0.changeOfTotal(now: total).text) since the baseline" } ?? ""
        lines.append(
            "Line coverage: **\(total.percentText)** "
                + "(\(groupingDigits(total.covered)) of \(groupingDigits(total.count)) lines)"
                + totalChange + ".")
        let regions = CoverageCount(addingPresent: modules.map(\.regions))
        if let regions {
            lines += ["", regionLine(regions)]
        }
        lines.append("")
        lines += moduleTable
        return lines.joined(separator: "\n") + "\n"
    }

    /// Lines and, where the export counts them, regions, each in the same columns.
    private var moduleTable: [String] {
        let hasRegions = modules.contains { $0.regions != nil }
        let columns =
            columnTitles(share: "Line coverage", total: "Lines")
            + (hasRegions ? columnTitles(share: "Region coverage", total: "Regions") : [])
        return [
            Self.tableRow(["Module"] + columns),
            "| --- |" + String(repeating: " ---: |", count: columns.count),
        ]
            + modules.map { module in
                Self.tableRow(
                    [module.name] + lineCells(module) + (hasRegions ? regionCells(module) : []))
            }
    }

    private func columnTitles(share: String, total: String) -> [String] {
        [share] + (comparison == nil ? [] : ["Change"]) + ["Missed", total]
    }

    private func lineCells(_ module: ModuleTotals) -> [String] {
        metricCells(
            share: module.lines.percentText,
            change: comparison?.change(ofModule: module.name, now: module.lines),
            covered: module.lines.covered, total: module.lines.count)
    }

    /// Dashes where this module has no region data while others do.
    private func regionCells(_ module: ModuleTotals) -> [String] {
        guard let regions = module.regions else {
            return columnTitles(share: "", total: "").map { _ in "–" }
        }
        return metricCells(
            share: regions.percentText,
            change: comparison?.regionChange(ofModule: module.name, now: regions),
            covered: regions.covered, total: regions.total)
    }

    private func metricCells(
        share: String, change: CoverageChange?, covered: Int, total: Int
    ) -> [String] {
        [share] + (change.map { [$0.text] } ?? [])
            + [groupingDigits(total - covered), groupingDigits(total)]
    }

    private static func tableRow(_ cells: [String]) -> String {
        "| \(cells.joined(separator: " | ")) |"
    }

    private func regionLine(_ regions: CoverageCount) -> String {
        let change =
            comparison.map { ", \($0.regionChange(now: regions).text) since the baseline" } ?? ""
        return "Region coverage: **\(regions.percentText)** "
            + "(\(groupingDigits(regions.covered)) of \(groupingDigits(regions.total)) regions)"
            + change + "."
    }
}
