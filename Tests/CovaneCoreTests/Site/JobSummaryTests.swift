import Testing

@testable import CovaneCore

/// Markdown runs a line into the list item or paragraph above it unless a blank line
/// separates them.
@Suite struct JobSummaryTests {
    private let counts = TestCounts(total: 2, failed: 0, skipped: 0)

    @Test func lineCoverageStartsAfterTheTestGroupList() {
        let markdown = JobSummary(
            files: [], tests: counts, commit: nil,
            testGroups: [RunTotals.TestGroup(label: "unit", counts: counts)]
        ).markdown

        #expect(markdown.contains("- unit: 2 passed, 0 failed, 0 skipped\n\nLine coverage:"))
    }

    @Test func lineCoverageStartsAfterTheTestTotal() {
        let markdown = JobSummary(files: [], tests: counts, commit: nil).markdown

        #expect(markdown.contains("0 skipped.\n\nLine coverage:"))
    }

    @Test func incompleteCoverageIncludesNoticeAndOmitsBaselineDeltas() {
        let files = [
            FileTotals(relativePath: "Core/Model.swift", lines: LineSummary(count: 10, covered: 8))
        ]
        let baseline = RunTotals(
            commit: "old1234", date: .init(timeIntervalSince1970: 0), tests: nil,
            files: [
                FileTotals(
                    relativePath: "Core/Model.swift", lines: LineSummary(count: 10, covered: 10))
            ])
        let markdown = JobSummary(
            files: files, tests: TestCounts(total: 5, failed: 1, skipped: 0), commit: "abc1234",
            baseline: baseline, incompleteCoverage: true
        ).markdown

        #expect(markdown.contains("Tests failed: coverage may be incomplete."))
        #expect(!markdown.contains("since the baseline"))
        #expect(!markdown.contains("| Change |"))
    }
}
