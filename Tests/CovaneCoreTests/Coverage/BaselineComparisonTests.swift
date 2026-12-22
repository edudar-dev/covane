import Foundation
import Testing

@testable import CovaneCore

@Suite enum Coverage {}

private func baselineRun(_ files: [FileTotals]) -> RunTotals {
    RunTotals(
        commit: "base000", date: Date(timeIntervalSince1970: 0), tests: nil, files: files)
}

extension Coverage {
    @Suite struct BaselineComparisonTests {

        private let comparison = BaselineComparison(
            baseline: baselineRun([
                FileTotals(
                    relativePath: "App/View.swift", lines: LineSummary(count: 10, covered: 5)),
                FileTotals(
                    relativePath: "App/Model.swift", lines: LineSummary(count: 10, covered: 9)),
            ]))

        @Test func aFileThatGainedCoverageShowsPointsWithAPlusSign() {
            let change = comparison.change(
                ofFile: "App/View.swift", now: LineSummary(count: 10, covered: 9))

            #expect(change == .points(40))
            #expect(change.text == "+40.0")
            #expect(change.styleName == "up")
        }

        @Test func aFileThatLostCoverageShowsPointsWithAMinusSign() {
            let change = comparison.change(
                ofFile: "App/Model.swift", now: LineSummary(count: 10, covered: 8))

            #expect(change.text == "-10.0")
            #expect(change.styleName == "down")
        }

        @Test func aMoveThatRoundsToNothingShowsZeroAsFlat() {
            let change = CoverageChange.points(0.04)

            #expect(change.text == "0.0")
            #expect(change.styleName == "flat")
        }

        @Test func aSmallLossIsNotShownAsNegativeZero() {
            #expect(CoverageChange.points(-0.04).text == "0.0")
        }

        @Test func aFileMissingFromTheBaselineIsNew() {
            let change = comparison.change(
                ofFile: "App/Fresh.swift", now: LineSummary(count: 4, covered: 4))

            #expect(change == .new)
            #expect(change.text == "new")
            #expect(change.styleName == "new")
        }

        @Test func aModuleIsComparedByItsCombinedLines() {
            let change = comparison.change(
                ofModule: "App", now: LineSummary(count: 20, covered: 17))

            let gain: Double = 17 * 100 / 20.0 - 70
            #expect(change == .points(gain))
        }

        @Test func aModuleMissingFromTheBaselineIsNew() {
            #expect(
                comparison.change(ofModule: "Tools", now: LineSummary(count: 4, covered: 4)) == .new
            )
        }

        @Test func aBaselineFileWithNoCodeCountsAsFullyCovered() {
            let empty = BaselineComparison(
                baseline: baselineRun([
                    FileTotals(
                        relativePath: "App/Empty.swift", lines: LineSummary(count: 0, covered: 0))
                ]))

            let change = empty.change(
                ofFile: "App/Empty.swift", now: LineSummary(count: 4, covered: 3))

            #expect(change == .points(-25))
        }

        @Test func missedLineChangeCountsRemovedUncoveredLines() {
            #expect(comparison.missedLineChange(now: LineSummary(count: 10, covered: 9)) == -5)
        }

        @Test func newFileCountComparesPathsRatherThanTotalCounts() {
            let current = [
                FileTotals(
                    relativePath: "App/View.swift", lines: LineSummary(count: 1, covered: 1)),
                FileTotals(relativePath: "App/New.swift", lines: LineSummary(count: 1, covered: 1)),
            ]
            #expect(comparison.newFileCount(in: current) == 1)
        }

        @Test func branchChangeUsesTheBaselinesBranchTotals() {
            let before = BaselineComparison(
                baseline: baselineRun([
                    FileTotals(
                        relativePath: "Kit/a.c", lines: LineSummary(count: 1, covered: 1),
                        branches: CoverageCount(total: 4, covered: 1))
                ]))
            #expect(before.branchChange(now: CoverageCount(total: 8, covered: 4)) == .points(25))
        }

        @Test func conditionsWithoutEarlierDataAreNew() {
            #expect(comparison.conditionChange(now: CoverageCount(total: 2, covered: 1)) == .new)
        }

        @Test func aNestedFolderIsComparedByItsCombinedFiles() {
            let nested = BaselineComparison(
                baseline: baselineRun([
                    FileTotals(
                        relativePath: "Kit/Sub/A.swift", lines: LineSummary(count: 10, covered: 5)),
                    FileTotals(
                        relativePath: "Kit/Sub/B.swift", lines: LineSummary(count: 10, covered: 9)),
                    FileTotals(
                        relativePath: "Kit/Other/C.swift", lines: LineSummary(count: 10, covered: 1)
                    ),
                ]))

            let change = nested.change(
                ofFolder: "Kit/Sub", now: LineSummary(count: 20, covered: 17))
            let gain: Double = 17 * 100 / 20.0 - 70
            #expect(change == .points(gain))
        }

        @Test func aNestedFolderMissingFromTheBaselineIsNew() {
            #expect(
                comparison.change(ofFolder: "App/Fresh", now: LineSummary(count: 4, covered: 4))
                    == .new)
        }

        @Test func aNestedFolderRegionChangeCombinesItsFilesRegions() {
            let nested = BaselineComparison(
                baseline: baselineRun([
                    FileTotals(
                        relativePath: "Kit/Sub/A.swift", lines: LineSummary(count: 10, covered: 5),
                        regions: CoverageCount(total: 4, covered: 2)),
                    FileTotals(
                        relativePath: "Kit/Sub/B.swift", lines: LineSummary(count: 10, covered: 5),
                        regions: CoverageCount(total: 4, covered: 4)),
                ]))

            let change = nested.regionChange(
                ofFolder: "Kit/Sub", now: CoverageCount(total: 8, covered: 7))
            #expect(change == .points(87.5 - 75.0))
            #expect(
                nested.regionChange(
                    ofFolder: "Kit/Absent", now: CoverageCount(total: 4, covered: 4))
                    == .new)
        }
    }
}
