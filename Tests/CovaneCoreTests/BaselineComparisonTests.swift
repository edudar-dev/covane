import Foundation
import Testing

@testable import CovaneCore

private func baselineRun(_ files: [FileTotals]) -> RunTotals {
    RunTotals(commit: "base000", date: Date(timeIntervalSince1970: 0), tests: nil, files: files)
}

private let comparison = BaselineComparison(
    baseline: baselineRun([
        FileTotals(relativePath: "App/View.swift", lines: LineSummary(count: 10, covered: 5)),
        FileTotals(relativePath: "App/Model.swift", lines: LineSummary(count: 10, covered: 9)),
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
    let change = LineChange.points(0.04)

    #expect(change.text == "0.0")
    #expect(change.styleName == "flat")
}

@Test func aSmallLossIsNotShownAsNegativeZero() {
    #expect(LineChange.points(-0.04).text == "0.0")
}

@Test func aFileMissingFromTheBaselineIsNew() {
    let change = comparison.change(
        ofFile: "App/Fresh.swift", now: LineSummary(count: 4, covered: 4))

    #expect(change == .new)
    #expect(change.text == "new")
    #expect(change.styleName == "new")
}

@Test func aModuleIsComparedByItsCombinedLines() {
    let change = comparison.change(ofModule: "App", now: LineSummary(count: 20, covered: 17))

    #expect(change == .points(17 * 100 / 20.0 - 70))
}

@Test func aModuleMissingFromTheBaselineIsNew() {
    #expect(comparison.change(ofModule: "Tools", now: LineSummary(count: 4, covered: 4)) == .new)
}

@Test func aBaselineFileWithNoCodeCountsAsFullyCovered() {
    let empty = BaselineComparison(
        baseline: baselineRun([
            FileTotals(relativePath: "App/Empty.swift", lines: LineSummary(count: 0, covered: 0))
        ]))

    let change = empty.change(ofFile: "App/Empty.swift", now: LineSummary(count: 4, covered: 3))

    #expect(change == .points(-25))
}
