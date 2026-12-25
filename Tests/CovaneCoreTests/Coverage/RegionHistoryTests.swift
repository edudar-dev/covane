import Foundation
import Testing

@testable import CovaneCore

extension Coverage {
    @Suite struct RegionHistoryTests {
        private let secondsPerDay = 86_400.0

        private func run(_ day: Int, covered: Int = 90, regions: CoverageCount?) -> RunTotals {
            RunTotals(
                commit: "run\(day)", date: Date(timeIntervalSince1970: Double(day) * secondsPerDay),
                tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Kit/A.swift",
                        lines: LineSummary(count: 100, covered: covered),
                        regions: regions)
                ])
        }

        private func page(_ runs: [RunTotals]) throws -> String {
            try HistoryPage(
                title: "Kit", runs: runs.map { HistoryRun(folder: $0.commit ?? "", totals: $0) }
            ).html.withCompactHTMLLayout
        }

        private let half = CoverageCount(total: 4, covered: 2)
        private let threeQuarters = CoverageCount(total: 4, covered: 3)

        @Test func theChartPlotsRecordedRegions() {
            let chart = CoverageTrend(runs: [run(0, regions: half)]).chart
            #expect(chart.contains("<title>run0 · Regions 50.0% (2 of 4)</title>"))
        }

        @Test func theSparklinesScaleFitsLinesAlone() {
            let trend = CoverageTrend(runs: [
                run(0, covered: 90, regions: half), run(1, covered: 100, regions: half),
            ])
            #expect(trend.sparkline.contains(#"d="M 4.00,28.00 L 116.00,4.00""#))
        }

        @Test func theHistoryListsRegionsAfterLines() throws {
            let html = try page([run(0, regions: half)])
            #expect(html.contains(#"<th class="lines">Lines</th><th class="regions">Regions</th>"#))
            #expect(
                html.contains(#"<td class="regions"><span class="percent low">50.0%</span></td>"#))
        }

        @Test func aRunsRegionsShowTheirChangeFromThePreviousRun() throws {
            let html = try page([run(0, regions: half), run(1, regions: threeQuarters)])
            #expect(
                html.contains(
                    #"<span class="percent medium">75.0%</span> <span class="change up">+25.0</span>"#
                ))
        }

        @Test func aRunRecordedWithoutRegionsShowsADash() throws {
            let html = try page([run(0, regions: nil), run(1, regions: half)])
            #expect(html.contains(#"<td class="regions">—</td>"#))
        }

        @Test func theLegendKeysTheRegionSeries() throws {
            let html = try page([run(0, regions: half)])
            #expect(html.contains(#"<span class="swatch trend-regions-swatch"></span>Regions"#))
        }

        @Test func aHistoryWithoutRegionsLeavesThemOut() throws {
            let html = try page([run(0, regions: nil)])
            #expect(!html.contains(">Regions<"))
            #expect(!html.contains("trend-regions-swatch"))
        }

    }
}
