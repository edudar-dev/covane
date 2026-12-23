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
}
