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

@Test func trendOrdersRunsAndPlotsTheirPercentages() {
    let trend = CoverageTrend(runs: [trendRun(1, covered: 100), trendRun(0, covered: 0)])
    #expect(trend.sparkline.contains(#"points="4.0,28.0 116.0,4.0"#))
}

@Test func trendBreaksLinesAtUnavailableRunsAndMarksThem() {
    let trend = CoverageTrend(runs: [
        trendRun(0, covered: 50), trendRun(1, covered: 0, unavailable: "Tests failed"),
        trendRun(2, covered: 100),
    ])
    #expect(trend.chart.contains(#"class="trend-unavailable""#))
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
    #expect(trend.chart.contains(#"class="trend-branches""#))
    #expect(trend.chart.contains(#"class="trend-conditions""#))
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
    #expect(html.components(separatedBy: #"<circle class="trend-branches""#).count == 3)
}

@Test func trendScalesToTheRangeOfItsValues() {
    let trend = CoverageTrend(runs: [trendRun(0, covered: 90), trendRun(1, covered: 100)])
    #expect(trend.sparkline.contains(#"points="4.0,28.0 116.0,4.0"#))
    #expect(trend.scaleText == "90.0%–100.0%")
}

@Test func trendKeepsAMinimumSpanSoSmallChangesStayFlat() {
    let trend = CoverageTrend(runs: [trendRun(0, covered: 98), trendRun(1, covered: 99)])
    #expect(trend.scaleText == "96.5%–100.0%")
    #expect(!trend.sparkline.contains(#"points="4.0,28.0 116.0,4.0"#))
}

@Test func trendBridgesAGapWithADashedSegmentBetweenTheRunsEitherSide() {
    let trend = CoverageTrend(runs: [
        trendRun(0, covered: 50), trendRun(1, covered: 0, unavailable: "Tests failed"),
        trendRun(2, covered: 100),
    ])
    #expect(
        trend.chart.contains(
            #"<polyline class="trend-lines trend-gap" points="4.0,156.0 636.0,4.0"/>"#))
}

@Test func trendDrawsNoBridgeWithoutAGap() {
    let trend = CoverageTrend(runs: [trendRun(0, covered: 50), trendRun(1, covered: 100)])
    #expect(!trend.chart.contains("trend-gap"))
}

@Test func everyRecordedValueHasAMarkerNamingItsRunAndNumbers() {
    let chart = CoverageTrend(runs: [trendRun(0, covered: 50), trendRun(1, covered: 100)]).chart
    #expect(chart.contains("<title>run0 · Lines 50.0% (50 of 100)</title></circle>"))
    #expect(chart.contains("<title>run1 · Lines 100.0% (100 of 100)</title></circle>"))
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
