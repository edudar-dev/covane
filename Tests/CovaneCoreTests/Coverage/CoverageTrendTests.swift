import Foundation
import Testing

@testable import CovaneCore

extension Coverage {
    @Suite struct CoverageTrendTests {
        private let trendDate = Date(timeIntervalSince1970: 0)
        private let trendDay: TimeInterval = 86_400

        private func trendRun(_ day: Int, covered: Int, unavailable: String? = nil) -> RunTotals {
            RunTotals(
                commit: "run\(day)", date: trendDate + Double(day) * trendDay, tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/File.swift",
                        lines: LineSummary(count: 100, covered: covered))
                ],
                unavailable: unavailable)
        }

        private func axisValues(in chart: String) -> [String] {
            chart.matches(of: /class="trend-value"[^>]*>([^<]+)</).map { String($0.output.1) }
        }

        @Test func trendOrdersRunsAndPlotsTheirPercentages() {
            let trend = CoverageTrend(runs: [trendRun(1, covered: 100), trendRun(0, covered: 0)])
            #expect(trend.sparkline.contains(#"points="4.0,28.0 116.0,4.0"#))
        }

        @Test func trendLeavesIncompleteRunsOutLikeUnavailableRuns() {
            let incomplete = RunTotals(
                commit: "run1", date: trendDate + trendDay, tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/File.swift",
                        lines: LineSummary(count: 100, covered: 10))
                ], incompleteCoverage: true)
            let trend = CoverageTrend(runs: [
                trendRun(0, covered: 80), incomplete, trendRun(2, covered: 90),
            ])

            #expect(trend.chart.contains(#"class="trend-unavailable trend-dot""#))
            #expect(trend.chart.contains("run1 · No coverage data"))
            #expect(!trend.chart.contains("run1 · Lines"))
            #expect(trend.chart.contains("trend-gap"))
            #expect(axisValues(in: trend.chart) == ["90.0%", "85.0%", "80.0%"])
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

        @Test func trendBridgesAGapWithADashedLineThroughItsNoDataDot() {
            let trend = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 0, unavailable: "Tests failed"),
                trendRun(2, covered: 100),
            ])
            #expect(
                trend.chart.contains(
                    #"<polyline class="trend-lines trend-gap" points="4.0,156.0 84.0,156.0 164.0,4.0"/>"#
                ))
        }

        @Test func trendDrawsNoBridgeWithoutAGap() {
            let trend = CoverageTrend(runs: [trendRun(0, covered: 50), trendRun(1, covered: 100)])
            #expect(!trend.chart.contains("trend-gap"))
        }

        @Test func everyRecordedValueHasAMarkerNamingItsRunAndNumbers() {
            let chart = CoverageTrend(runs: [trendRun(0, covered: 50), trendRun(1, covered: 100)])
                .chart
            #expect(chart.contains("<title>run0 · Lines 50.0% (50 of 100)</title></path>"))
            #expect(chart.contains("<title>run1 · Lines 100.0% (100 of 100)</title></path>"))
        }

        @Test func aNoDataMarkerNamesItsRun() {
            let chart = CoverageTrend(runs: [trendRun(0, covered: 0, unavailable: "Tests failed")])
                .chart
            #expect(chart.contains("<title>run0 · No coverage data</title>"))
        }

        @Test func theSparklineHighlightsItsLatestPointWithoutAxes() {
            let sparkline = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 100),
            ])
            .sparkline
            #expect(sparkline.contains(#"<circle class="trend-lines" cx="116.0" cy="4.0""#))
            #expect(sparkline.contains(#"class="trend-area""#))
            #expect(!sparkline.contains("trend-grid"))
        }

        @Test func aMarkerForARunWithoutACommitNamesItsDate() {
            let run = RunTotals(
                unavailableBecause: "Tests failed", commit: nil, subject: nil, date: trendDate)
            #expect(
                CoverageTrend(runs: [run]).chart.contains("<title>01-01 · No coverage data</title>")
            )
        }

        @Test func aMarkerShortensAndEscapesItsCommit() {
            let run = RunTotals(
                unavailableBecause: "Tests failed", commit: "<abcdefghij", subject: nil,
                date: trendDate)
            #expect(
                CoverageTrend(runs: [run]).chart.contains(
                    "<title>&lt;abcdef · No coverage data</title>"))
        }

        @Test func theChartDrawsAGridLineForEachAxisValue() {
            let chart = CoverageTrend(runs: [trendRun(0, covered: 90), trendRun(1, covered: 100)])
                .chart
            #expect(chart.components(separatedBy: #"class="trend-grid""#).count - 1 == 3)
        }

        @Test func aChartWithNothingPlottedHasNoPercentageAxis() {
            let chart = CoverageTrend(runs: [trendRun(0, covered: 0, unavailable: "Tests failed")])
                .chart
            #expect(axisValues(in: chart).isEmpty)
            #expect(!chart.contains("trend-grid"))
        }

        private let keptRunCount = 100

        private func keptRuns() -> [RunTotals] {
            (0..<keptRunCount).map { trendRun($0, covered: 50) }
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
            #expect(chart.contains(#"viewBox="0 0 1000.0 160.0""#))
            #expect(
                chart.components(separatedBy: #"class="trend-lines trend-dot""#).count - 1
                    == keptRunCount)
            #expect(chart.contains(#"d="M996.0,"#))
        }

        @Test func theChartHasNoCommitLabels() {
            let chart = CoverageTrend(runs: [trendRun(0, covered: 50), trendRun(1, covered: 100)])
                .chart
            #expect(!chart.contains("trend-commit"))
        }

        @Test func aMarkerShowsTheCommitMessageOnASecondLine() {
            let run = RunTotals(
                commit: "abc1234", subject: "Fix sorting", date: trendDate, tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/File.swift", lines: LineSummary(count: 2, covered: 1))
                ])
            #expect(
                CoverageTrend(runs: [run]).chart.contains(
                    "<title>abc1234 · Lines 50.0% (1 of 2)\nFix sorting</title>"))
        }

        @Test func aNoDataMarkerShowsTheCommitMessageEscaped() {
            let run = RunTotals(
                unavailableBecause: "Tests failed", commit: "abc1234", subject: "Fix <more> & less",
                date: trendDate)
            #expect(
                CoverageTrend(runs: [run]).chart.contains(
                    "<title>abc1234 · No coverage data\nFix &lt;more&gt; &amp; less</title>"))
        }

        private func noDataDots(in chart: String) -> [String] {
            chart.matches(of: /class="trend-unavailable trend-dot" d="M([0-9.,]+)h0"/)
                .map { String($0.output.1) }
        }

        private func failedRun(_ day: Int) -> RunTotals {
            trendRun(day, covered: 0, unavailable: "Tests failed")
        }

        @Test func aNoDataDotKeepsTheValueOfThePriorMeasurement() {
            let chart = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 100), failedRun(2), failedRun(3),
            ]).chart
            #expect(noDataDots(in: chart) == ["164.0,4.0", "244.0,4.0"])
        }

        @Test func aNoDataRunHasADotForEachSeriesMeasuredBefore() {
            let older = RunTotals(
                commit: "old", date: trendDate, tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/File.c", lines: LineSummary(count: 2, covered: 2),
                        branches: CoverageCount(total: 2, covered: 1))
                ])
            let chart = CoverageTrend(runs: [older, failedRun(1)]).chart
            #expect(noDataDots(in: chart) == ["84.0,4.0", "84.0,156.0"])
        }

        @Test func aNoDataDotWithNoPriorMeasurementSitsAtZero() {
            let chart = CoverageTrend(runs: [failedRun(0), trendRun(1, covered: 100)]).chart
            #expect(noDataDots(in: chart) == ["4.0,156.0"])
            #expect(axisValues(in: chart) == ["100.0%", "50.0%", "0.0%"])
        }

        @Test func theSparklineBreaksItsLineAtARunWithoutData() {
            let sparkline = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 100), failedRun(2),
                trendRun(3, covered: 100), trendRun(4, covered: 50),
            ]).sparkline
            #expect(sparkline.contains(#"points="4.0,28.0 32.0,4.0""#))
            #expect(sparkline.contains(#"points="88.0,4.0 116.0,28.0""#))
            #expect(!sparkline.contains("trend-gap"))
        }

        @Test func theSparklineDrawsNoMarkForARunWithoutData() {
            let sparkline = CoverageTrend(runs: [trendRun(0, covered: 50), failedRun(1)]).sparkline
            #expect(!sparkline.contains("trend-unavailable"))
        }

        @Test func theSparklinesScaleIgnoresARunWithNothingMeasuredBeforeIt() {
            let sparkline = CoverageTrend(runs: [
                failedRun(0), trendRun(1, covered: 50), trendRun(2, covered: 100),
            ]).sparkline
            #expect(sparkline.contains(#"points="60.0,28.0 116.0,4.0""#))
        }

        private func seriesGroup(_ name: String, in chart: String) -> String {
            let after = chart.components(separatedBy: #"<g data-series="\#(name)">"#).dropFirst()
                .first
            return after?.components(separatedBy: "</g>").first ?? ""
        }

        @Test func aSeriesGroupsItsLinesAndDotsIncludingTheNoDataOnes() {
            let chart = CoverageTrend(runs: [
                trendRun(0, covered: 50), failedRun(1), trendRun(2, covered: 100),
            ])
            .chart
            let lines = seriesGroup("lines", in: chart)
            #expect(lines.contains("trend-gap"))
            #expect(lines.contains(#"class="trend-lines trend-dot""#))
            #expect(lines.contains(#"class="trend-unavailable trend-dot""#))
        }

        @Test func aNoDataDotAtZeroStaysOutsideEverySeries() {
            let chart = CoverageTrend(runs: [failedRun(0), trendRun(1, covered: 100)]).chart
            #expect(chart.contains(#"class="trend-unavailable trend-dot""#))
            #expect(!seriesGroup("lines", in: chart).contains("trend-unavailable"))
        }

        private func scales(in chart: String) throws -> [String: SeriesRescaling.Scale] {
            guard let found = chart.firstMatch(of: /class="trend-scales">([^<]*)</) else {
                return [:]
            }
            return try JSONDecoder().decode(
                [String: SeriesRescaling.Scale].self, from: Data(found.output.1.utf8))
        }

        private func linesAndBranches(_ day: Int, linesCovered: Int) -> RunTotals {
            RunTotals(
                commit: "run\(day)", date: trendDate + Double(day) * trendDay, tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/File.c",
                        lines: LineSummary(count: 100, covered: linesCovered),
                        branches: CoverageCount(total: 2, covered: 1))
                ])
        }

        private var twoSeries: [RunTotals] {
            [linesAndBranches(0, linesCovered: 90), linesAndBranches(1, linesCovered: 100)]
        }

        @Test func aChoiceOfSeriesHasAnAxisFittedToThem() throws {
            let linesAlone = try scales(in: CoverageTrend(runs: twoSeries).chart)["lines"]
            #expect(linesAlone?.values == ["100.0%", "95.0%", "90.0%"])
            #expect(linesAlone?.transform == "matrix(1 0 0 5.0000 0 -16.0000)")
        }

        @Test func everySeriesTogetherKeepTheDrawnAxis() throws {
            let all = try scales(in: CoverageTrend(runs: twoSeries).chart)["lines branches"]
            #expect(all?.values == ["100.0%", "75.0%", "50.0%"])
            #expect(all?.transform == "matrix(1 0 0 1.0000 0 0.0000)")
        }

        @Test func aRefittedAxisStillReachesTheDotAtZero() throws {
            let chart = CoverageTrend(runs: [failedRun(-1)] + twoSeries).chart
            #expect(try scales(in: chart)["lines"]?.values.last == "0.0%")
        }

        @Test func aChartOfOneSeriesHasNothingToRescale() {
            let chart = CoverageTrend(runs: [trendRun(0, covered: 50)]).chart
            #expect(!chart.contains("trend-scales"))
        }

        private func regionRun(_ day: Int, covered: Int) -> RunTotals {
            RunTotals(
                commit: "run\(day)", date: trendDate + Double(day) * trendDay, tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/File.swift",
                        lines: LineSummary(count: 100, covered: 100),
                        regions: CoverageCount(total: 100, covered: covered))
                ])
        }

        @Test func theRegionSparklinePlotsRegionsOnItsOwnAxis() {
            let trend = CoverageTrend(runs: [regionRun(0, covered: 0), regionRun(1, covered: 50)])
            #expect(
                trend.regionSparkline.contains(
                    #"<polyline class="trend-regions" points="4.0,28.0 116.0,4.0"/>"#))
        }

        @Test func theRegionSparklineIsEmptyWhenNoRunRecordedRegions() {
            #expect(CoverageTrend(runs: [trendRun(0, covered: 50)]).regionSparkline.isEmpty)
        }

        @Test func sparklineAndTrendChartTemplatesAreEmbedded() {
            #expect(EmbeddedWebAssets.templates["sparkline"] != nil)
            #expect(EmbeddedWebAssets.templates["trend-chart"] != nil)
        }

        private func endLabel(_ series: String, _ name: String, left: String, top: String) -> String
        {
            #"<span class="trend-end" data-series="\#(series)" aria-hidden="true" "#
                + #"style="left: \#(left)%; top: \#(top)px">"#
                + #"<span class="swatch trend-\#(series)-swatch"></span>\#(name)</span>"#
        }

        @Test func everySeriesIsNamedBesideItsLastValue() {
            let chart = CoverageTrend(runs: twoSeries).chart
            #expect(chart.contains(endLabel("lines", "Lines", left: "95.5", top: "7.0")))
            #expect(chart.contains(endLabel("branches", "Branches", left: "95.5", top: "153.0")))
        }

        @Test func aChartOfOneSeriesNamesNoLineEnd() {
            let chart = CoverageTrend(runs: [trendRun(0, covered: 50)]).chart
            #expect(!chart.contains("trend-end"))
        }

        @Test func aSeriesThatStopsBeingRecordedIsNamedWhereItsLineStops() {
            let chart = CoverageTrend(runs: twoSeries + [trendRun(2, covered: 100)]).chart
            #expect(chart.contains(endLabel("branches", "Branches", left: "50.0", top: "153.0")))
        }

        @Test func aNameClearsTheNoDataDotsAfterItsLine() {
            let chart = CoverageTrend(runs: twoSeries + [failedRun(2)]).chart
            #expect(chart.contains(#"left: 97.6%; top: 7.0px"><span class="swatch trend-lines"#))
        }

        @Test func aRefittedAxisMovesTheNamesWithTheirLines() throws {
            let scales = try scales(in: CoverageTrend(runs: twoSeries).chart)
            #expect(scales["lines"]?.ends == ["lines": "7.0"])
            #expect(scales["branches"]?.ends == ["branches": "80.0"])
            #expect(scales["lines branches"]?.ends == ["lines": "7.0", "branches": "153.0"])
        }

        private func wideRun(
            _ day: Int, lines: Int, regions: Int, branches: Int? = nil
        ) -> RunTotals {
            RunTotals(
                commit: "run\(day)", date: trendDate + Double(day) * trendDay, tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/File.c",
                        lines: LineSummary(count: 100, covered: lines),
                        regions: CoverageCount(total: 100, covered: regions),
                        branches: branches.map { CoverageCount(total: 100, covered: $0) })
                ])
        }

        @Test func aSeriesStoppedMidChartDoesNotPushLabelsAtTheRightEdge() {
            // 20 runs fill the 1000 px chart. Branches stops at run 9 (~48% width) at the
            // same 50% height as Regions at the right edge; even at phone width they cannot
            // overlap horizontally.
            let runs = (0..<20).map { day in
                wideRun(day, lines: 100, regions: 50, branches: day <= 9 ? 50 : nil)
            }
            let chart = CoverageTrend(runs: runs).chart
            #expect(chart.contains(endLabel("regions", "Regions", left: "99.6", top: "153.0")))
            #expect(chart.contains(endLabel("branches", "Branches", left: "47.4", top: "153.0")))
        }

        @Test func aSeriesStoppedNearTheRightEdgeStillSpreadsForPhoneWidth() {
            // Branches stops at run 13 (~68% width) at the same 50% height as Regions at
            // the right edge. On a 1000 px chart they sit ~310 px apart, but at phone width
            // they are within labelRoom and must still move apart.
            let runs = (0..<20).map { day in
                wideRun(day, lines: 100, regions: 50, branches: day <= 13 ? 50 : nil)
            }
            let chart = CoverageTrend(runs: runs).chart
            #expect(chart.contains(endLabel("regions", "Regions", left: "99.6", top: "139.0")))
            #expect(chart.contains(endLabel("branches", "Branches", left: "68.3", top: "153.0")))
        }

    }
}
