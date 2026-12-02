import Foundation

/// The Markdown CI appends to the GitHub Actions job summary: test counts, total line
/// and region coverage and a row per module.
public struct JobSummary: Sendable {
    private let modules: [ModuleTotals]
    private let tests: TestCounts?
    private let testGroups: [RunTotals.TestGroup]
    private let commit: String?
    private let comparison: BaselineComparison?

    /// - Parameter baseline: an earlier run to compare with; with it, the total line and
    ///   the module table show the change since then.
    public init(
        files: [FileTotals], tests: TestCounts?, commit: String?, baseline: RunTotals? = nil,
        testGroups: [RunTotals.TestGroup] = []
    ) {
        self.comparison = baseline.map(BaselineComparison.init)
        self.modules = ModuleTotals.grouping(files)
        self.tests = tests
        self.testGroups = testGroups
        self.commit = commit
    }

    public var markdown: String {
        let total = LineSummary(adding: modules.map(\.lines))
        var lines = [commit.map { "### Coverage at \($0)" } ?? "### Coverage", ""]
        if let tests {
            lines.append(
                "**\(tests.totalText)**: \(groupingDigits(tests.passed)) passed, "
                    + "\(groupingDigits(tests.failed)) failed, \(groupingDigits(tests.skipped)) skipped."
            )
        }
        for group in testGroups {
            let counts = group.counts
            let label = (group.label ?? "Tests").replacingOccurrences(of: "\n", with: " ")
            lines.append(
                "- \(label): \(counts.passed) passed, \(counts.failed) failed, \(counts.skipped) skipped"
            )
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
        let hasRegions = regions != nil
        let columns =
            ["Line coverage"] + (comparison == nil ? [] : ["Change"]) + ["Missed", "Lines"]
            + (hasRegions ? ["Regions"] : [])
        lines += [
            "",
            "| Module | \(columns.joined(separator: " | ")) |",
            "| --- |" + String(repeating: " ---: |", count: columns.count),
        ]
        for module in modules {
            let missed = module.lines.count - module.lines.covered
            let changeCell =
                comparison.map { " \($0.change(ofModule: module.name, now: module.lines).text) |" }
                ?? ""
            let regionCell = hasRegions ? " \(module.regions?.percentText ?? "–") |" : ""
            lines.append(
                "| \(module.name) | \(module.lines.percentText) |\(changeCell) "
                    + "\(groupingDigits(missed)) | \(groupingDigits(module.lines.count)) |"
                    + regionCell)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func regionLine(_ regions: CoverageCount) -> String {
        let change =
            comparison.map { ", \($0.regionChange(now: regions).text) since the baseline" } ?? ""
        return "Region coverage: **\(regions.percentText)** "
            + "(\(groupingDigits(regions.covered)) of \(groupingDigits(regions.total)) regions)"
            + change + "."
    }
}
