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

        private func html(
            _ files: [FileTotals], baseline: RunTotals? = nil
        ) -> String {
            IndexPage(title: "Kit", files: files, tests: nil, commit: nil, baseline: baseline)
                .html.withCompactHTMLLayout
        }

        /// The markup from `start` up to the next `end`, so one block can be checked alone.
        private func block(in html: String, from start: String, to end: String) throws -> String {
            let opening = try #require(html.range(of: start))
            let rest = opening.upperBound..<html.endIndex
            let closing = try #require(html.range(of: end, range: rest))
            return String(html[opening.lowerBound..<closing.upperBound])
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

        @Test func theStripShowsEachCountsChangeAgainstTheBaseline() throws {
            let strip = try block(
                in: html(regionFiles, baseline: earlierRun), from: #"<section class="strip""#,
                to: "</section>")

            #expect(strip.contains(#"<span class="change up">-10 since baseline</span>"#))
            #expect(strip.contains(#"<span class="change up">-5 since baseline</span>"#))
            #expect(strip.contains("1 new since baseline"))
        }
    }
}
