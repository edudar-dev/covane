import Foundation
import Testing

@testable import CovaneCore

extension Coverage {
    @Suite struct RegionIndexTests {
        private let covered = CoverageCount(total: 4, covered: 3)
        private let earlierCovered = CoverageCount(total: 4, covered: 2)

        private func file(
            _ path: String, regions: CoverageCount?, branches: CoverageCount? = nil
        ) -> FileTotals {
            FileTotals(
                relativePath: path, lines: LineSummary(count: 10, covered: 9), regions: regions,
                branches: branches)
        }

        private func index(_ files: [FileTotals], baseline: [FileTotals]? = nil) -> String {
            let earlier = baseline.map {
                RunTotals(commit: nil, date: Date(timeIntervalSince1970: 0), tests: nil, files: $0)
            }
            return IndexPage(title: "Kit", files: files, tests: nil, commit: nil, baseline: earlier)
                .html.withCompactHTMLLayout
        }

        private let regionCard =
            #"<h2>Region coverage</h2><p class="value">75.0<span class="percent-unit">%</span></p>"#
        private let regionCells =
            #"<span class="regions"><span class="percent medium">75.0%</span></span><span class="regions-missed">1</span>"#
        private let noRegionCells =
            #"<span class="regions">–</span><span class="regions-missed">–</span>"#

        @Test func theIndexShowsARegionCoverageCardWithItsCounts() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(html.contains(regionCard + #"<p class="detail">3 of 4 regions</p>"#))
        }

        @Test func moduleAndFileRowsShowTheirRegions() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(html.components(separatedBy: regionCells).count - 1 == 2)
        }

        @Test func aFileWithoutRegionsShowsADashBesideOthersThatHaveThem() {
            let html = index([
                file("Kit/A.swift", regions: covered), file("Kit/B.swift", regions: nil),
            ])
            #expect(html.contains(noRegionCells))
        }

        @Test func theRegionColumnsComeBeforeBranches() {
            let html = index([file("Kit/A.swift", regions: covered, branches: covered)])
            #expect(
                html.contains(
                    #"data-sort="regionMissed" data-first="descending">Missed</button><span class="branches">Branches</span>"#
                ))
            #expect(html.contains(#"<body class="index-page has-regions has-branches">"#))
        }

        /// The headings of the section the label names, in order.
        private func cardTitles(inRow label: String, of html: String) -> [String] {
            guard let start = html.range(of: #"aria-label="\#(label)">"#),
                let end = html.range(of: "</section>", range: start.upperBound..<html.endIndex)
            else { return [] }
            return html[start.upperBound..<end.lowerBound].matches(of: /<h2>([^<]+)<\/h2>/).map {
                String($0.output.1)
            }
        }

        @Test func theRegionCardSitsBesideTheLineCard() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(
                cardTitles(inRow: "Coverage summary", of: html) == [
                    "Line coverage", "Region coverage",
                ])
        }

        @Test func bothMissedCountsAndTheFilesShareTheCountsRow() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(
                cardTitles(inRow: "Coverage counts", of: html)
                    == ["Missed lines", "Missed regions", "Files"])
        }

        @Test func aReportWithoutRegionsHasLineCoverageAloneAboveTwoCounts() {
            let html = index([file("Kit/A.swift", regions: nil)])
            #expect(cardTitles(inRow: "Coverage summary", of: html) == ["Line coverage"])
            #expect(cardTitles(inRow: "Coverage counts", of: html) == ["Missed lines", "Files"])
        }

        @Test func theMissedRegionsCardCountsTheUncoveredRegions() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(html.contains(#"<h2>Missed regions</h2><p class="value">1</p>"#))
        }

        @Test func theMissedRegionsCardShowsItsChangeSinceTheBaseline() {
            let html = index(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: earlierCovered)])
            #expect(
                html.contains(
                    #"<p class="value">1</p><p class="detail"><span class="change up">-1 since baseline</span>"#
                ))
        }

        @Test func theMissedRegionsCardIsNewWhenTheBaselineHasNoRegions() {
            let html = index(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: nil)])
            #expect(
                html.contains(
                    #"<p class="value">1</p><p class="detail"><span class="change new">new</span> since baseline</p>"#
                ))
        }

        @Test func theRegionCardChartsTheRegionTrend() {
            let secondsPerDay: TimeInterval = 86_400
            let earlierFiles = [file("Kit/A.swift", regions: earlierCovered)]
            let currentFiles = [file("Kit/A.swift", regions: covered)]
            let earlier = RunTotals(
                commit: nil, date: Date(timeIntervalSince1970: 0), tests: nil, files: earlierFiles)
            let current = RunTotals(
                commit: nil, date: Date(timeIntervalSince1970: secondsPerDay), tests: nil,
                files: currentFiles)
            let html = IndexPage(
                title: "Kit", files: currentFiles, tests: nil, commit: nil,
                trend: CoverageTrend(runs: [earlier, current])
            ).html
            #expect(html.contains(#"<path class="trend-regions trend-line""#))
            #expect(!html.contains("<circle"))
        }

        @Test func anExportWithoutRegionsLeavesNoTraceOfThem() {
            let html = index([file("Kit/A.swift", regions: nil)])
            #expect(!html.contains("Region"))
            #expect(!html.contains("has-regions"))
        }

        @Test func theRegionCardShowsItsChangeSinceTheBaseline() {
            let html = index(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: earlierCovered)])
            #expect(
                html.contains(
                    #"<span class="change up">+25.0 pp</span> since baseline</p>"#
                        + #"<p class="detail">3 of 4 regions"#))
        }

        @Test func theRegionCardIsNewWhenTheBaselineHasNoRegions() {
            let html = index(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: nil)])
            #expect(
                html.contains(
                    #"<span class="change new">new</span> since baseline</p>"#
                        + #"<p class="detail">3 of 4 regions"#))
        }

        private func occurrences(of text: String, in html: String) -> Int {
            html.components(separatedBy: text).count - 1
        }

        @Test func moduleAndFileRowsShowTheirRegionChange() {
            let html = index(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: earlierCovered)])
            let cell = #"<span class="regions-change"><span class="change up">+25.0</span></span>"#
            #expect(occurrences(of: cell, in: html) == 2)
        }

        @Test func aRowWhoseBaselineHadNoRegionsIsNew() {
            let html = index(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: nil)])
            let cell = #"<span class="regions-change"><span class="change new">new</span></span>"#
            #expect(occurrences(of: cell, in: html) == 2)
        }

        @Test func aRowWithoutRegionsHasADashForItsRegionChange() {
            let html = index(
                [file("Kit/A.swift", regions: covered), file("Kit/B.swift", regions: nil)],
                baseline: [file("Kit/A.swift", regions: covered)])
            #expect(html.contains(noRegionCells + #"<span class="regions-change">–</span>"#))
        }

        @Test func rowsCarryTheirRegionValuesForSorting() {
            let html = index(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: earlierCovered)])
            #expect(
                html.contains(
                    #"data-region-percent="75.00" data-region-missed="1" data-region-change="25.00""#
                ))
        }

        @Test func rowsCarryTheirLineChangeForSorting() {
            let html = index(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: covered)])
            #expect(html.contains(#"data-change="0.00""#))
            #expect(html.contains(#"data-sort="change" data-first="ascending">Change</button>"#))
        }

        @Test func aNewRegionChangeHasNoValueToSortBy() {
            let html = index(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: nil)])
            #expect(!html.contains("data-region-change"))
        }

        private let overallBar =
            #"<span class="bar" title="Overall 82.5%: lines 90.0%, regions 75.0%"><span class="fill medium" style="width: 82.5%"></span></span>"#

        @Test func theRowBarShowsTheOverallShare() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(occurrences(of: overallBar, in: html) == 2)
        }

        @Test func rowsSortByTheirOverallShare() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(html.contains(#"data-overall="82.50""#))
            #expect(
                html.contains(
                    #"<button type="button" class="bar" data-sort="overall" data-first="ascending">Overall</button>"#
                ))
        }

        @Test func aReportOfLinesAloneKeepsAPlainBar() {
            let html = index([file("Kit/A.swift", regions: nil)])
            #expect(
                html.contains(#"<span class="bar"><span class="fill high" style="width: 90.0%">"#))
            #expect(!html.contains("Overall"))
            #expect(!html.contains("data-overall"))
        }

        @Test func theLineShareColumnIsHeadedByItsMetric() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(html.contains(#"data-sort="percent" data-first="ascending">Lines</button>"#))
        }

        @Test func theRegionShareColumnIsHeadedByItsMetric() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(
                html.contains(#"data-sort="regionPercent" data-first="ascending">Regions</button>"#)
            )
        }

        @Test func theColumnsHaveOneHeadingRow() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(occurrences(of: #"<div class="row "#, in: html) == 1)
        }

        private let compactToggle =
            #"<label class="compact-toggle"><input id="compact" type="checkbox"> Compact</label>"#

        @Test func aReportWithRegionsOffersACompactViewBesideTheFilter() {
            let html = index([file("Kit/A.swift", regions: covered)])
            #expect(
                html.contains(#"aria-label="Filter files">"# + compactToggle + "</div>"))
        }

        @Test func aReportWithoutRegionsOffersACompactView() {
            #expect(index([file("Kit/A.swift", regions: nil)]).contains(compactToggle))
        }

    }
}
