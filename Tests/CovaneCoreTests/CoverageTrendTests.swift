import Foundation
import Testing

@testable import CovaneCore

private let trendDate = Date(timeIntervalSince1970: 0)
private let trendDay: TimeInterval = 86_400

private func trendRun(_ day: Int, covered: Int, unavailable: String? = nil) -> RunTotals {
    RunTotals(
        commit: "run\(day)", date: trendDate + Double(day) * trendDay, tests: nil,
        files: [
            FileTotals(
                relativePath: "Core/File.swift", lines: LineSummary(count: 100, covered: covered))
        ],
        unavailable: unavailable)
}

private func axisValues(in chart: String) -> [String] {
    chart.matches(of: /class="trend-value"[^>]*>([^<]+)</).map { String($0.output.1) }
}

private func commitTicks(in chart: String) -> [String] {
    chart.matches(of: /class="trend-commit[^"]*"[^>]*>([^<]+)</).map { String($0.output.1) }
}

@Test func trendOrdersRunsAndPlotsTheirPercentages() {
    let trend = CoverageTrend(runs: [trendRun(1, covered: 100), trendRun(0, covered: 0)])
    #expect(trend.sparkline.contains(#"points="4.0,28.0 116.0,4.0"#))
}

@Test func trendBreaksLinesAtUnavailableRunsAndMarksThem() {
    let trend = CoverageTrend(runs: [
        trendRun(0, covered: 50), trendRun(1, covered: 0, unavailable: "Tests failed"),
        trendRun(2, covered: 100),
    ])
    #expect(trend.chart.contains(#"class="trend-unavailable trend-dot""#))
    #expect(trend.chart.contains("No coverage data"))
}

@Test func emptyTrendHasNoChart() {
    #expect(CoverageTrend(runs: []).chart.isEmpty)
}

@Test func singleRunTrendShowsADot() {
    #expect(CoverageTrend(runs: [trendRun(0, covered: 50)]).sparkline.contains("circle"))
}

@Test func chartIncludesAvailableMetricsButSparklineIsLinesOnly() {
    let files = [
        FileTotals(
            relativePath: "Core/File.c", lines: LineSummary(count: 10, covered: 9),
            branches: CoverageCount(total: 2, covered: 1),
            conditions: CoverageCount(total: 4, covered: 3))
    ]
    let trend = CoverageTrend(runs: [
        RunTotals(commit: nil, date: trendDate, tests: nil, files: files)
    ])
    #expect(trend.chart.contains(#"class="trend-branches trend-dot""#))
    #expect(trend.chart.contains(#"class="trend-conditions trend-dot""#))
    #expect(!trend.sparkline.contains("trend-branches"))
}

@Test func missingMetricsBreakOnlyTheirOwnSeries() {
    let older = RunTotals(
        commit: "old", date: trendDate, tests: nil,
        files: [
            FileTotals(
                relativePath: "Core/File.c", lines: LineSummary(count: 10, covered: 5),
                branches: CoverageCount(total: 2, covered: 1))
        ])
    let middle = trendRun(1, covered: 75)
    let newer = RunTotals(
        commit: "new", date: trendDate + 2 * trendDay, tests: nil,
        files: [
            FileTotals(
                relativePath: "Core/File.c", lines: LineSummary(count: 10, covered: 10),
                branches: CoverageCount(total: 2, covered: 2))
        ])
    let html = CoverageTrend(runs: [older, middle, newer]).chart
    #expect(html.contains(#"<polyline class="trend-lines""#))
    #expect(!html.contains(#"<polyline class="trend-branches""#))
    #expect(html.components(separatedBy: #"class="trend-branches trend-dot""#).count == 3)
}

@Test func trendScalesToTheRangeOfItsValues() {
    let trend = CoverageTrend(runs: [trendRun(0, covered: 90), trendRun(1, covered: 100)])
    #expect(trend.sparkline.contains(#"points="4.0,28.0 116.0,4.0"#))
    #expect(axisValues(in: trend.chart) == ["100.0%", "95.0%", "90.0%"])
}

@Test func trendKeepsAMinimumSpanSoSmallChangesStayFlat() {
    let trend = CoverageTrend(runs: [trendRun(0, covered: 98), trendRun(1, covered: 99)])
    #expect(axisValues(in: trend.chart) == ["100.0%", "98.2%", "96.5%"])
    #expect(!trend.sparkline.contains(#"points="4.0,28.0 116.0,4.0"#))
}

@Test func trendBridgesAGapWithADashedSegmentBetweenTheRunsEitherSide() {
    let trend = CoverageTrend(runs: [
        trendRun(0, covered: 50), trendRun(1, covered: 0, unavailable: "Tests failed"),
        trendRun(2, covered: 100),
    ])
    #expect(
        trend.chart.contains(
            #"<polyline class="trend-lines trend-gap" points="4.0,156.0 164.0,4.0"/>"#))
}

@Test func trendDrawsNoBridgeWithoutAGap() {
    let trend = CoverageTrend(runs: [trendRun(0, covered: 50), trendRun(1, covered: 100)])
    #expect(!trend.chart.contains("trend-gap"))
}

@Test func everyRecordedValueHasAMarkerNamingItsRunAndNumbers() {
    let chart = CoverageTrend(runs: [trendRun(0, covered: 50), trendRun(1, covered: 100)]).chart
    #expect(chart.contains("<title>run0 · Lines 50.0% (50 of 100)</title></path>"))
    #expect(chart.contains("<title>run1 · Lines 100.0% (100 of 100)</title></path>"))
}

@Test func aNoDataMarkerNamesItsRun() {
    let chart = CoverageTrend(runs: [trendRun(0, covered: 0, unavailable: "Tests failed")]).chart
    #expect(chart.contains("<title>run0 · No coverage data</title>"))
}

@Test func theSparklineHasNoAxesOrMarkers() {
    let sparkline = CoverageTrend(runs: [trendRun(0, covered: 50), trendRun(1, covered: 100)])
        .sparkline
    #expect(!sparkline.contains("circle"))
    #expect(!sparkline.contains("trend-grid"))
}

@Test func aMarkerForARunWithoutACommitNamesItsDate() {
    let run = RunTotals(
        unavailableBecause: "Tests failed", commit: nil, subject: nil, date: trendDate)
    #expect(CoverageTrend(runs: [run]).chart.contains("<title>01-01 · No coverage data</title>"))
}

@Test func aMarkerShortensAndEscapesItsCommit() {
    let run = RunTotals(
        unavailableBecause: "Tests failed", commit: "<abcdefghij", subject: nil, date: trendDate)
    #expect(
        CoverageTrend(runs: [run]).chart.contains("<title>&lt;abcdef · No coverage data</title>"))
}

@Test func theChartDrawsAGridLineForEachAxisValue() {
    let chart = CoverageTrend(runs: [trendRun(0, covered: 90), trendRun(1, covered: 100)]).chart
    #expect(chart.components(separatedBy: #"class="trend-grid""#).count - 1 == 3)
}

@Test func aChartWithNothingPlottedHasNoPercentageAxis() {
    let chart = CoverageTrend(runs: [trendRun(0, covered: 0, unavailable: "Tests failed")]).chart
    #expect(axisValues(in: chart).isEmpty)
    #expect(!chart.contains("trend-grid"))
}

@Test func aShortHistoryLabelsEveryRun() {
    let chart = CoverageTrend(runs: [trendRun(0, covered: 50), trendRun(1, covered: 100)]).chart
    #expect(commitTicks(in: chart) == ["run0", "run1"])
}

private let keptRunCount = 100

private func keptRuns() -> [RunTotals] {
    (0..<keptRunCount).map { trendRun($0, covered: 50) }
}

@Test func aLongHistoryLabelsEightEvenlySpacedRuns() {
    let chart = CoverageTrend(runs: keptRuns()).chart
    #expect(
        commitTicks(in: chart) == [0, 14, 28, 42, 57, 71, 85, 99].map { "run\($0)" })
}

@Test func narrowScreensKeepFourOfTheCommitLabels() {
    let chart = CoverageTrend(runs: keptRuns()).chart
    let kept = chart.matches(of: /class="trend-commit(?: first| last)?"[^>]*>([^<]+)</)
    #expect(kept.map { String($0.output.1) } == ["run0", "run28", "run71", "run99"])
}

@Test func fewRunsStayCloseTogetherInsteadOfStretching() {
    let chart = CoverageTrend(runs: [
        trendRun(0, covered: 50), trendRun(1, covered: 100), trendRun(2, covered: 100),
    ]).chart
    #expect(chart.contains(#"points="4.0,156.0 84.0,4.0 164.0,4.0""#))
    #expect(chart.contains(#"style="width: min(100%, 168.0px)""#))
}

@Test func everyKeptRunFitsTheChartWidth() {
    let chart = CoverageTrend(runs: keptRuns()).chart
    #expect(chart.contains(#"viewBox="0 0 1000.0 176.0""#))
    #expect(
        chart.components(separatedBy: #"class="trend-lines trend-dot""#).count - 1 == keptRunCount)
    #expect(chart.contains(#"d="M996.0,"#))
}

@Test func aCommitLabelShowsItsMessageOnHover() {
    let run = RunTotals(
        commit: "abc1234", subject: #"Fix "sorting" & <more>"#, date: trendDate, tests: nil,
        files: [])
    #expect(
        CoverageTrend(runs: [run]).chart.contains(
            #"title="Fix &quot;sorting&quot; &amp; &lt;more&gt;">abc1234</span>"#))
}

@Test func aCommitLabelWithoutAMessageHasNoTooltip() {
    let chart = CoverageTrend(runs: [trendRun(0, covered: 50)]).chart
    #expect(!chart.contains("title=\""))
}

@Test func aCommitLabelIsEscaped() {
    let run = RunTotals(commit: "<abcdefghij", date: trendDate, tests: nil, files: [])
    #expect(commitTicks(in: CoverageTrend(runs: [run]).chart) == ["&lt;abcdef"])
}

@Test func noDataMarkersSitBelowTheLowestGridLine() {
    let chart = CoverageTrend(runs: [
        trendRun(0, covered: 50), trendRun(1, covered: 0, unavailable: "Tests failed"),
    ]).chart
    #expect(chart.contains(#"class="trend-grid" style="top: 156.0px""#))
    #expect(chart.contains(#"class="trend-unavailable trend-dot" d="M84.0,168.0h0""#))
}
