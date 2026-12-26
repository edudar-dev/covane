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
            #expect(trend.sparkline.contains(#"d="M 4.00,28.00 L 116.00,4.00""#))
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

            #expect(trend.chart.contains(#"class="trend-lines trend-gap""#))
            #expect(!trend.chart.contains("trend-unavailable"))
            #expect(axisValues(in: trend.chart) == ["90.0%", "85.0%", "80.0%"])
        }

        @Test func trendBreaksLinesAtUnavailableRuns() {
            let trend = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 0, unavailable: "Tests failed"),
                trendRun(2, covered: 100),
            ])
            #expect(trend.chart.contains(#"class="trend-lines trend-gap""#))
            #expect(!trend.chart.contains("trend-unavailable"))
        }

        @Test func emptyTrendHasNoChart() {
            #expect(CoverageTrend(runs: []).chart.isEmpty)
        }

        @Test func singleRunTrendOmitsSparkline() {
            #expect(CoverageTrend(runs: [trendRun(0, covered: 50)]).sparkline.isEmpty)
        }

        @Test func sparklineIsEmptyWhenNoSegmentHasTwoPoints() {
            let sparkline = CoverageTrend(runs: [
                trendRun(0, covered: 50), failedRun(1), trendRun(2, covered: 100),
            ]).sparkline
            #expect(sparkline.isEmpty)
        }

        @Test func chartIncludesAvailableMetricsButSparklineIsLinesOnly() {
            let files = [
                FileTotals(
                    relativePath: "Core/File.c", lines: LineSummary(count: 10, covered: 9),
                    branches: CoverageCount(total: 2, covered: 1),
                    conditions: CoverageCount(total: 4, covered: 3))
            ]
            let trend = CoverageTrend(runs: [
                RunTotals(commit: nil, date: trendDate, tests: nil, files: files),
                RunTotals(commit: nil, date: trendDate + trendDay, tests: nil, files: files),
            ])
            #expect(trend.chart.contains(#"class="trend-branches trend-line""#))
            #expect(trend.chart.contains(#"class="trend-conditions trend-line""#))
            #expect(trend.sparkline.contains("trend-lines"))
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
            #expect(html.contains(#"<path class="trend-lines trend-line""#))
            #expect(!html.contains(#"<path class="trend-branches trend-line""#))
            #expect(html.contains(#"class="trend-branches trend-island""#))
            #expect(html.contains(#"class="trend-branches trend-anchor""#))
        }

        @Test func trendScalesToTheRangeOfItsValues() {
            let trend = CoverageTrend(runs: [trendRun(0, covered: 90), trendRun(1, covered: 100)])
            #expect(trend.sparkline.contains(#"d="M 4.00,28.00 L 116.00,4.00""#))
            #expect(axisValues(in: trend.chart) == ["100.0%", "95.0%", "90.0%"])
        }

        @Test func trendKeepsAMinimumSpanSoSmallChangesStayFlat() {
            let trend = CoverageTrend(runs: [trendRun(0, covered: 98), trendRun(1, covered: 99)])
            #expect(axisValues(in: trend.chart) == ["100.0%", "97.5%", "95.0%"])
            #expect(!trend.sparkline.contains(#"d="M 4.00,28.00 L 116.00,4.00""#))
        }

        @Test func trendBridgesAGapWithASingleStraightDashedLine() {
            let trend = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 0, unavailable: "Tests failed"),
                trendRun(2, covered: 100),
            ])
            #expect(
                trend.chart.contains(
                    #"<line class="trend-lines trend-gap" x1="4.00" y1="156.00" x2="164.00" y2="4.00"/>"#
                ))
        }

        @Test func trendDrawsNoBridgeWithoutAGap() {
            let trend = CoverageTrend(runs: [trendRun(0, covered: 50), trendRun(1, covered: 100)])
            #expect(!trend.chart.contains("trend-gap"))
        }

        @Test func contiguousRunOmitsPerCommitDotsAndKeepsOnlyRightmostAnchor() {
            let chart = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 75), trendRun(2, covered: 100),
            ]).chart
            #expect(!chart.contains("<polyline"))
            #expect(chart.contains(#"<path class="trend-lines trend-line" d="M 4.00,156.00 C "#))
            #expect(!chart.contains("trend-island"))
            #expect(
                chart.components(separatedBy: #"class="trend-lines trend-anchor""#).count - 1 == 1)
            #expect(chart.contains("<title>run2 · Lines 100.0% (100 of 100)</title></path>"))
        }

        @Test func theSparklineShadesMeasuredSegmentsWithoutDotsOrAxes() {
            let sparkline = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 100),
            ])
            .sparkline
            #expect(!sparkline.contains("<circle"))
            #expect(sparkline.contains(#"class="trend-area""#))
            #expect(!sparkline.contains("trend-grid"))
        }

        @Test func theSparklineDrawsNoDotsForIsolatedSinglePointSegments() {
            let sparkline = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 100), failedRun(2),
                trendRun(3, covered: 75),
            ]).sparkline
            #expect(sparkline.contains(#"<path class="trend-lines trend-line""#))
            #expect(!sparkline.contains("<circle"))
        }

        @Test func aMarkerForARunWithoutACommitNamesItsDate() {
            let run = RunTotals(
                commit: nil, subject: nil, date: trendDate, tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/File.swift", lines: LineSummary(count: 2, covered: 1))
                ])
            #expect(
                CoverageTrend(runs: [run]).chart.contains(
                    "<title>01-01 · Lines 50.0% (1 of 2)</title>"))
        }

        @Test func aMarkerShortensAndEscapesItsCommit() {
            let run = RunTotals(
                commit: "<abcdefghij", subject: "Fix <more> & less", date: trendDate, tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/File.swift", lines: LineSummary(count: 2, covered: 1))
                ])
            #expect(
                CoverageTrend(runs: [run]).chart.contains(
                    "<title>&lt;abcdef · Lines 50.0% (1 of 2)\nFix &lt;more&gt; &amp; less</title>"
                ))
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
            #expect(chart.contains(#"data-positions="4.00 84.00 164.00""#))
            #expect(chart.contains(#"style="width: min(100%, 168.0px)""#))
        }

        @Test func everyKeptRunFitsTheChartWidth() {
            let chart = CoverageTrend(runs: keptRuns()).chart
            #expect(chart.contains(#"viewBox="0 0 1000.0 172.0""#))
            #expect(chart.contains(#"d="M996.00,"#))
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

        private struct DecodedPoints: Decodable, Equatable {
            let name: String
            let ys: [Double?]
            let measured: [Bool]
        }

        private func pointData(in chart: String) throws -> [DecodedPoints] {
            guard let found = chart.firstMatch(of: /class="trend-points">([^<]*)</) else {
                return []
            }
            return try JSONDecoder().decode(
                [DecodedPoints].self, from: Data(found.output.1.utf8))
        }

        private func failedRun(_ day: Int) -> RunTotals {
            trendRun(day, covered: 0, unavailable: "Tests failed")
        }

        @Test func gapCommitsInterpolateLinearDisplayYAlongDashedBridge() throws {
            let chart = CoverageTrend(runs: [
                trendRun(0, covered: 50), failedRun(1), failedRun(2), trendRun(3, covered: 100),
            ]).chart
            let lines = try #require(pointData(in: chart).first { $0.name == "lines" })
            #expect(lines.measured == [true, false, false, true])
            #expect(lines.ys == [156.0, 105.33, 54.67, 4.0])
        }

        @Test func leadingAndTrailingGapsHaveNoBridgeAndDoNotForceZeroAxis() throws {
            let chart = CoverageTrend(runs: [
                failedRun(0), trendRun(1, covered: 80), trendRun(2, covered: 90), failedRun(3),
            ]).chart
            #expect(axisValues(in: chart) == ["90.0%", "85.0%", "80.0%"])
            #expect(!chart.contains("trend-gap"))
            let lines = try #require(pointData(in: chart).first { $0.name == "lines" })
            #expect(lines.measured == [false, true, true, false])
            #expect(lines.ys == [nil, 156.0, 4.0, nil])
        }

        @Test func isolatedSingleCommitBetweenGapsRendersAnIslandDot() {
            let chart = CoverageTrend(runs: [
                failedRun(0), trendRun(1, covered: 60), failedRun(2), trendRun(3, covered: 80),
                trendRun(4, covered: 90),
            ]).chart
            #expect(
                chart.components(separatedBy: #"class="trend-lines trend-island""#).count - 1 == 1)
            #expect(
                chart.components(separatedBy: #"class="trend-lines trend-anchor""#).count - 1 == 1)
        }

        @Test func multiSeriesChartAddsCrossingMasksToLowerSeries() throws {
            let chart = CoverageTrend(runs: twoSeries).chart
            #expect(chart.contains(#"<mask id="trend-mask-branches" maskUnits="userSpaceOnUse""#))
            #expect(chart.contains(#"class="trend-mask-cutout""#))
            #expect(chart.contains(#"mask="url(#trend-mask-branches)""#))
            #expect(!chart.contains(#"id="trend-mask-lines""#))
            let maskBody = try #require(
                chart.firstMatch(of: /<mask id="trend-mask-branches"[^>]*>([\s\S]*?)<\/mask>/))
            #expect(!String(maskBody.output.1).contains("trend-scalable"))
        }

        @Test func bottomCommitRailDistinguishesMeasuredAndGapCommits() {
            let chart = CoverageTrend(runs: [
                trendRun(0, covered: 50), failedRun(1), trendRun(2, covered: 100),
            ]).chart
            #expect(chart.components(separatedBy: #"class="trend-rail-tick""#).count - 1 == 2)
            #expect(
                chart.components(separatedBy: #"class="trend-rail-tick trend-rail-gap""#).count - 1
                    == 1)
        }

        @Test func bottomCommitRailSitsBelowBottomGridLineWithTallerTicks() {
            let chart = CoverageTrend(runs: [
                trendRun(0, covered: 50), failedRun(1), trendRun(2, covered: 100),
            ]).chart
            #expect(chart.contains(#"<span class="trend-grid" style="top: 156.0px"></span>"#))
            #expect(chart.contains(#"data-rail-top="162.00""#))
            #expect(
                chart.contains(
                    #"class="trend-rail-tick" x1="4.00" y1="162.00" x2="4.00" y2="168.00""#))
            #expect(
                chart.contains(
                    #"class="trend-rail-tick trend-rail-gap" x1="84.00" y1="162.00" x2="84.00" y2="165.00""#
                ))
            #expect(
                chart.contains(
                    #"class="trend-guide trend-selected-guide" y1="0" y2="162.00""#))
            #expect(
                chart.contains(
                    #"class="trend-guide trend-hover-guide" y1="0" y2="162.00""#))
        }

        @Test func chartEmitsSvgLayersInRequiredOrder() throws {
            let chart = CoverageTrend(runs: [
                trendRun(0, covered: 50), failedRun(1), trendRun(2, covered: 80),
                trendRun(3, covered: 100),
            ]).chart
            let markers = [
                #"class="trend-rail""#,
                #"class="trend-scalable trend-bridges""#,
                #"class="trend-scalable trend-lines-layer""#,
                #"class="trend-scalable trend-anchors""#,
                #"class="trend-selected-layer""#,
                #"class="trend-hover-layer""#,
                #"class="trend-hit""#,
            ]
            var cursor = chart.startIndex
            for marker in markers {
                let range = try #require(
                    chart.range(of: marker, range: cursor..<chart.endIndex),
                    "Missing or out-of-order SVG layer: \(marker)")
                cursor = range.upperBound
            }
        }

        @Test func theSparklineBreaksItsLineAtARunWithoutData() {
            let sparkline = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 100), failedRun(2),
                trendRun(3, covered: 100), trendRun(4, covered: 50),
            ]).sparkline
            #expect(sparkline.contains(#"d="M 4.00,28.00 L 32.00,4.00""#))
            #expect(sparkline.contains(#"d="M 88.00,4.00 L 116.00,28.00""#))
            #expect(!sparkline.contains("trend-gap"))
        }

        @Test func theSparklineDrawsNoMarkForARunWithoutData() {
            let sparkline = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 100), failedRun(2),
            ]).sparkline
            #expect(!sparkline.isEmpty)
            #expect(!sparkline.contains("trend-unavailable"))
        }

        @Test func theSparklinesScaleIgnoresARunWithNothingMeasuredBeforeIt() {
            let sparkline = CoverageTrend(runs: [
                failedRun(0), trendRun(1, covered: 50), trendRun(2, covered: 100),
            ]).sparkline
            #expect(sparkline.contains(#"d="M 60.00,28.00 L 116.00,4.00""#))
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

        @Test func aRefittedAxisIgnoresLeadingUnavailableRuns() throws {
            let chart = CoverageTrend(runs: [failedRun(-1)] + twoSeries).chart
            #expect(try scales(in: chart)["lines"]?.values == ["100.0%", "95.0%", "90.0%"])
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
                    #"<path class="trend-regions trend-line" d="M 4.00,28.00 L 116.00,4.00"/>"#))
        }

        @Test func theRegionSparklineIsEmptyWhenNoRunRecordedRegions() {
            #expect(CoverageTrend(runs: [trendRun(0, covered: 50)]).regionSparkline.isEmpty)
        }

        @Test func theRegionSparklineIsEmptyWhenOnlyOneRunRecordedRegions() {
            #expect(CoverageTrend(runs: [regionRun(0, covered: 50)]).regionSparkline.isEmpty)
        }

        @Test func sparklineAndTrendChartTemplatesAreEmbedded() {
            #expect(EmbeddedWebAssets.templates["sparkline"] != nil)
            #expect(EmbeddedWebAssets.templates["trend-chart"] != nil)
        }

        @Test func aMultiSeriesChartOmitsLineEndLabels() {
            let chart = CoverageTrend(runs: twoSeries).chart
            #expect(!chart.contains("trend-end"))
        }

        @Test func sparklineUsesMonotoneCubicPathForThreeOrMorePoints() {
            let sparkline = CoverageTrend(runs: [
                trendRun(0, covered: 50), trendRun(1, covered: 80), trendRun(2, covered: 100),
            ]).sparkline
            #expect(sparkline.contains(#"<path class="trend-lines trend-line" d="M 4.00,28.00 C "#))
            #expect(sparkline.contains(#" L 116.00,32.00 L 4.00,32.00 Z""#))
        }

    }
}
