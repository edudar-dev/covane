import Foundation
import Testing

@testable import CovaneCore

extension Site {
    /// The Coverage page's headline: paired metrics, then the ruled strip of counts.
    @Suite struct IndexPageSummaryTests {
        private let regionFiles = [
            FileTotals(
                relativePath: "Kit/a.swift", lines: LineSummary(count: 100, covered: 90),
                regions: CoverageCount(total: 20, covered: 15)),
            FileTotals(
                relativePath: "Kit/b.swift", lines: LineSummary(count: 50, covered: 50),
                regions: CoverageCount(total: 10, covered: 10)),
        ]

        private let earlierRun = RunTotals(
            commit: nil, date: Date(timeIntervalSince1970: 0), tests: nil,
            files: [
                FileTotals(
                    relativePath: "Kit/a.swift", lines: LineSummary(count: 100, covered: 80),
                    regions: CoverageCount(total: 20, covered: 10))
            ])

        private let secondsPerDay = 86_400.0

        private func trend() -> CoverageTrend {
            let runs = (0..<2).map { day in
                RunTotals(
                    commit: "run\(day)",
                    date: Date(timeIntervalSince1970: Double(day) * secondsPerDay), tests: nil,
                    files: [
                        FileTotals(
                            relativePath: "Kit/a.swift",
                            lines: LineSummary(count: 100, covered: 80 + day * 10),
                            regions: CoverageCount(total: 20, covered: 10 + day * 5))
                    ])
            }
            return CoverageTrend(runs: runs)
        }

        private func html(
            _ files: [FileTotals], baseline: RunTotals? = nil,
            trend: CoverageTrend = CoverageTrend(runs: [])
        ) -> String {
            IndexPage(
                title: "Kit", files: files, tests: nil, commit: nil, baseline: baseline,
                trend: trend
            ).html.withCompactHTMLLayout
        }

        /// The markup from `start` up to the next `end`, so one block can be checked alone.
        private func block(in html: String, from start: String, to end: String) throws -> String {
            let opening = try #require(html.range(of: start))
            let rest = opening.upperBound..<html.endIndex
            let closing = try #require(html.range(of: end, range: rest))
            return String(html[opening.lowerBound..<closing.upperBound])
        }

        @Test func lineAndRegionCoverageSitSideBySideInOneRow() throws {
            let html = html(regionFiles)

            let row = try block(
                in: html, from: #"<section class="metrics" aria-label="Coverage summary">"#,
                to: "</section>")
            let lines = try #require(row.range(of: "Line coverage</h2>"))
            let regions = try #require(row.range(of: "Region coverage</h2>"))
            #expect(lines.lowerBound < regions.lowerBound)
            #expect(row.components(separatedBy: #"<article class="metric""#).count == 3)
        }

        @Test func aReportOfLinesAloneHasOneMetric() throws {
            let html = html(sampleFiles)

            let row = try block(
                in: html, from: #"<section class="metrics" aria-label="Coverage summary">"#,
                to: "</section>")
            #expect(row.contains("Line coverage</h2>"))
            #expect(!row.contains("Region coverage"))
            #expect(row.components(separatedBy: #"<article class="metric""#).count == 2)
            #expect(!html.contains("metrics secondary"))
        }

        @Test func eachMetricShowsItsPercentageAndCoveredOfTotal() throws {
            let html = html(regionFiles)

            #expect(
                html.contains(
                    #"<h2>Line coverage</h2><p class="value">93.3<span class="percent-unit">%</span></p>"#
                        + #"<p class="detail">140 of 150 lines</p>"#))
            #expect(
                html.contains(
                    #"<h2>Region coverage</h2><p class="value">83.3<span class="percent-unit">%</span></p>"#
                        + #"<p class="detail">25 of 30 regions</p>"#))
        }

        @Test func eachMetricDrawsItsOwnSparkline() throws {
            let html = html(regionFiles, trend: trend())

            let lines = try block(in: html, from: "Line coverage</h2>", to: "</article>")
            let regions = try block(in: html, from: "Region coverage</h2>", to: "</article>")
            #expect(lines.contains("trend-lines"))
            #expect(!lines.contains("trend-regions"))
            #expect(regions.contains("trend-regions"))
        }

        @Test func baselineChangesAreInPercentagePoints() throws {
            let html = html(regionFiles, baseline: earlierRun)

            #expect(
                html.contains(
                    #"<h2>Line coverage</h2><p class="value">93.3<span class="percent-unit">%</span></p><p class="detail">"#
                        + #"<span class="change up">+13.3 pp</span> since baseline</p>"#
                        + #"<p class="detail">140 of 150 lines</p>"#))
            #expect(
                html.contains(
                    #"<span class="change up">+33.3 pp</span> since baseline</p>"#
                        + #"<p class="detail">25 of 30 regions</p>"#))
        }

        @Test func missedCountsAndFilesShareOneRuledStripBelowTheMetrics() throws {
            let html = html(regionFiles)

            let strip = try block(
                in: html, from: #"<section class="strip" aria-label="Coverage counts">"#,
                to: "</section>")
            let missedLines = try #require(strip.range(of: "Missed lines</h2>"))
            let missedRegions = try #require(strip.range(of: "Missed regions</h2>"))
            let files = try #require(strip.range(of: "Files</h2>"))
            #expect(missedLines.lowerBound < missedRegions.lowerBound)
            #expect(missedRegions.lowerBound < files.lowerBound)
            #expect(strip.contains(#"<h2>Missed lines</h2><p class="value">10</p>"#))
            #expect(strip.contains(#"<h2>Missed regions</h2><p class="value">5</p>"#))
            #expect(strip.contains(#"<h2>Files</h2><p class="value">2</p>"#))
            let metrics = try #require(html.range(of: #"<section class="metrics""#))
            let stripStart = try #require(html.range(of: #"<section class="strip""#))
            #expect(metrics.lowerBound < stripStart.lowerBound)
        }

        @Test func theStripLeavesOutMissedRegionsWhenThereAreNoRegions() throws {
            let strip = try block(
                in: html(sampleFiles), from: #"<section class="strip""#, to: "</section>")

            #expect(strip.contains("Missed lines</h2>"))
            #expect(strip.contains("Files</h2>"))
            #expect(!strip.contains("Missed regions"))
        }

        @Test func theStripShowsEachCountsChangeAgainstTheBaseline() throws {
            let strip = try block(
                in: html(regionFiles, baseline: earlierRun), from: #"<section class="strip""#,
                to: "</section>")

            #expect(strip.contains(#"<span class="change up">-10 since baseline</span>"#))
            #expect(strip.contains(#"<span class="change up">-5 since baseline</span>"#))
            #expect(strip.contains("1 new since baseline"))
        }

        @Test func countDividersAreInsetFromTheHorizontalRules() {
            let css = SiteStylesheet.contents

            #expect(css.contains(".count + .count::before {"))
            #expect(css.contains("inset-block: 12px;"))
            #expect(css.contains(".count:nth-child(odd)::before { display: none; }"))
        }

        @Test func onPhonesTheStripWrapsToTwoColumnsSoLongCountsFit() {
            let css = SiteStylesheet.contents

            #expect(
                css.contains(
                    ".strip { grid-auto-flow: row; grid-template-columns: repeat(2, minmax(0, 1fr)); }"
                ))
            #expect(css.contains(".count:last-child:nth-child(odd) { grid-column: 1 / -1; }"))
        }

        @Test func branchAndConditionMetricsFollowTheStripAsSecondaryMetrics() throws {
            let file = FileTotals(
                relativePath: "Kit/a.c", lines: LineSummary(count: 10, covered: 8),
                branches: CoverageCount(total: 8, covered: 5),
                conditions: CoverageCount(total: 4, covered: 1))
            let html = html([file])

            let countsStart = try #require(html.range(of: #"<section class="strip""#))
            let secondary = try #require(html.range(of: #"<section class="metrics secondary""#))
            #expect(countsStart.lowerBound < secondary.lowerBound)
            #expect(
                html.contains(
                    #"<h2>Branch coverage</h2><p class="value">62.5<span class="percent-unit">%</span></p>"#
                ))
            #expect(
                html.contains(
                    #"<h2>Condition coverage</h2><p class="value">25.0<span class="percent-unit">%</span></p>"#
                ))
        }
    }
}
