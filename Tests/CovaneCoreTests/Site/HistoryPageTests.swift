import Foundation
import Testing

@testable import CovaneCore

extension Site {
    @Suite struct HistoryPageTests {
        /// 2026-12-01T08:30:00Z
        private let newestDate = Date(timeIntervalSince1970: 1_796_113_800)
        private let secondsPerDay = 86_400.0

        private func run(
            _ folder: String, daysAgo: Double = 0, covered: Int = 9, subject: String? = nil
        ) -> HistoryRun {
            let totals = RunTotals(
                commit: folder, subject: subject, date: newestDate - daysAgo * secondsPerDay,
                tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/Model.swift",
                        lines: LineSummary(count: 10, covered: covered))
                ])
            return HistoryRun(folder: folder, totals: totals)
        }

        private func page(_ runs: [HistoryRun], title: String = "Kit") throws -> String {
            try HistoryPage(title: title, runs: runs).html.withCompactHTMLLayout
        }

        private var threeRuns: [HistoryRun] {
            [
                run("1111111", daysAgo: 2), run("3333333", daysAgo: 0),
                run("2222222", daysAgo: 1),
            ]
        }

        @Test func theHistoryPageStaysOpenAndChartsCoverageInTheMarkup() throws {
            let html = try page(threeRuns)

            #expect(!html.contains("http-equiv=\"refresh\""))
            #expect(html.contains("<svg class=\"coverage-trend\""))
        }

        @Test func aScriptRewritesTheDatesInTheViewersTimeZone() throws {
            let html = try page(threeRuns)

            #expect(html.contains(#"querySelectorAll("time[datetime]")"#))
            #expect(html.contains("getHours()"))
        }

        @Test func theListHoldsEveryRunNewestFirst() throws {
            let html = try page(threeRuns)

            let hrefs = html.matches(of: /class="commit"><a href="(\d{7})\/index\.html"/).map {
                String($0.output.1)
            }
            #expect(hrefs == ["3333333", "2222222", "1111111"])
        }

        @Test func runsBuiltAtTheSameTimeAreOrderedByFolder() throws {
            let html = try page([run("bbbbbbb"), run("aaaaaaa")])

            let first = try #require(
                html.range(of: "class=\"commit\"><a href=\"aaaaaaa/index.html"))
            let second = try #require(
                html.range(of: "class=\"commit\"><a href=\"bbbbbbb/index.html"))
            #expect(first.lowerBound < second.lowerBound)
        }

        @Test func aRowShowsTheDateTheLineCoverageAndTheSubject() throws {
            let html = try page([run("abc1234", covered: 9, subject: "Fix <b>sorting</b> & more")])

            #expect(
                html.contains(#"<time datetime="2026-12-01T08:30:00Z">2026-12-01 08:30 UTC</time>"#)
            )
            #expect(html.contains(#"<span class="percent high">90.0%</span>"#))
            #expect(html.contains("Fix &lt;b&gt;sorting&lt;/b&gt; &amp; more"))
        }

        @Test func aRunWithoutASubjectStillListsItsOtherColumns() throws {
            let html = try page([run("abc1234", subject: nil)])

            #expect(html.contains(#"<td class="subject"></td>"#))
        }

        @Test func theHistoryPageHasAnActiveHistoryTabAndLinksToTheLatestReport() throws {
            let html = try page(threeRuns, title: "Kit & Tools")

            #expect(html.contains(#"<link rel="stylesheet" href="report.css">"#))
            #expect(html.contains(#"<h1 class="site-title">Kit &amp; Tools</h1>"#))
            #expect(html.contains("<title>History · Kit &amp; Tools</title>"))
            #expect(html.contains(#"href="3333333/index.html">Coverage</a>"#))
            #expect(html.contains(#"href="index.html" aria-current="page">History</a>"#))
        }

        @Test func aFolderNameIsEncodedInTheLink() throws {
            let html = try page([run("pr 7#a")])

            #expect(html.contains(#"href="pr%207%23a/index.html""#))
        }

        @Test func noRunsIsAnError() {
            #expect(throws: HistoryPageError.noRuns) {
                try HistoryPage(title: "Kit", runs: [])
            }
        }

        @Test func aRunWithoutCoverageShowsItsReasonEscapedInPlaceOfTheLineCoverage() throws {
            let unavailable = HistoryRun(
                folder: "abc1234",
                totals: RunTotals(
                    unavailableBecause: "<b>Tests</b> failed", commit: "abc1234", subject: nil,
                    date: newestDate))

            let html = try page([unavailable])

            #expect(html.contains(#"<td class="lines"><span class="unavailable">"#))
            #expect(html.contains("&lt;b&gt;Tests&lt;/b&gt; failed"))
            #expect(!html.contains("%</span>"))
            #expect(html.contains(#"href="abc1234/index.html""#))
        }

        @Test func theHistoryPageListsTheNewestUnavailableRunWithoutRedirecting() throws {
            let unavailable = HistoryRun(
                folder: "9999999",
                totals: RunTotals(
                    unavailableBecause: "Tests failed", commit: "9999999", subject: nil,
                    date: newestDate + secondsPerDay))

            let html = try page(threeRuns + [unavailable])

            #expect(html.contains("href=\"9999999/index.html\""))
            #expect(!html.contains("http-equiv=\"refresh\""))
        }

        @Test func historyComparesCoverageWithThePreviousAvailableRun() throws {
            let html = try page([run("old", daysAgo: 1, covered: 7), run("new", covered: 9)])
            #expect(html.contains(#"<span class="change up">+20.0</span>"#))
            #expect(!html.contains(">Branches</th>"))
            #expect(!html.contains(">Conditions</th>"))
        }

        @Test func historyShowsRecordedBranchAndConditionColumns() throws {
            let totals = RunTotals(
                commit: "abc1234", date: newestDate, tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/a.c", lines: LineSummary(count: 10, covered: 9),
                        branches: CoverageCount(total: 4, covered: 3),
                        conditions: CoverageCount(total: 2, covered: 1))
                ])
            let html = try page([HistoryRun(folder: "abc1234", totals: totals)])
            // Classed like their cells, so the stylesheet hides both together.
            #expect(html.contains(#"<th class="branches">Branches</th>"#))
            #expect(html.contains(#"<th class="conditions">Conditions</th>"#))
            #expect(html.contains("75.0%"))
            #expect(html.contains("50.0%"))
        }

        @Test(arguments: [true, false, nil])
        func historyOnlyLinksTestsWhenTheNewestRunWroteATestsPage(hasTestsPage: Bool?) throws {
            let totals = RunTotals(
                commit: "abc1234", date: newestDate, tests: nil, files: [],
                hasTestsPage: hasTestsPage)
            let html = try page([HistoryRun(folder: "abc1234", totals: totals)])
            #expect(
                html.contains(#"href="abc1234/tests.html">Tests</a>"#) == (hasTestsPage == true))
        }

        @Test func historyDeltasSkipUnavailableRuns() throws {
            let unavailable = HistoryRun(
                folder: "middle",
                totals: RunTotals(
                    unavailableBecause: "Tests failed", commit: "middle", subject: nil,
                    date: newestDate - secondsPerDay))
            let html = try page([
                run("old", daysAgo: 2, covered: 7), unavailable, run("new", covered: 9),
            ])
            #expect(html.contains(#"<span class="change up">+20.0</span>"#))
            #expect(html.contains(#"class="trend-unavailable trend-dot""#))
        }

        @Test func historyLegendDescribesMissingCoverageAsGrey() throws {
            let html = try page(threeRuns)

            #expect(html.contains("Grey marks: no data"))
            #expect(!html.contains("Red marks: no data"))
        }

        @Test func theHistoryLegendKeysEachRecordedMetricWithASwatch() throws {
            let html = try page(threeRuns)

            #expect(html.contains(#"<span class="swatch trend-lines-swatch"></span>Lines"#))
            #expect(!html.contains("trend-branches-swatch"))
            #expect(!html.contains("trend-conditions-swatch"))
        }

        @Test func unavailableChartMarksUseTheNeutralThemeColour() {
            #expect(SiteStylesheet.contents.contains(".trend-unavailable { fill: var(--muted); }"))
        }

        @Test func theHistoryHeaderOmitsTheCommitCountSummary() throws {
            let html = try page(threeRuns)
            #expect(!html.contains(#"<p class="totals">"#))
            #expect(html.contains("<title>History · Kit</title>"))
        }

        @Test func theCommitMessageColumnIsHeadedMessage() throws {
            #expect(try page(threeRuns).contains("<th>Commit</th><th>Message</th>"))
        }

        @Test func aRecordedSeriesHasALegendToggleThatStartsOn() throws {
            #expect(
                try page(threeRuns).contains(
                    #"<label><input type="checkbox" data-toggle="lines" checked><span class="swatch trend-lines-swatch"></span>Lines</label>"#
                ))
        }

        @Test func theNoDataKeyIsNotAToggle() throws {
            let html = try page(threeRuns)

            #expect(html.components(separatedBy: #"type="checkbox""#).count - 1 == 1)
        }

        @Test func theTooltipGoesBelowADotWithNoRoomUnderTheHeader() throws {
            let html = try page(threeRuns)

            #expect(html.contains(#"querySelector(".page-header").getBoundingClientRect().bottom"#))
            #expect(html.contains("above < headerBottom ? at.y + gap : above"))
        }

        @Test func aScriptShowsTheDotsTitlesAfterAShortDelay() throws {
            let html = try page(threeRuns)

            #expect(html.contains(#"querySelectorAll(".trend-dot")"#))
            #expect(html.contains("setTimeout"))
        }

        @Test func aScriptRescalesTheChartWhenTheLegendChanges() throws {
            #expect(try page(threeRuns).contains(#"addEventListener("change""#))
        }

        @Test func aMissingOptionalMetricShowsADashWhenAnotherRunRecordedIt() throws {
            let withRegions = HistoryRun(
                folder: "withreg",
                totals: RunTotals(
                    commit: "withreg", date: newestDate, tests: nil,
                    files: [
                        FileTotals(
                            relativePath: "Core/a.c", lines: LineSummary(count: 10, covered: 9),
                            regions: CoverageCount(total: 4, covered: 3))
                    ]))
            let withoutRegions = run("without", daysAgo: 1)

            let html = try page([withRegions, withoutRegions])

            #expect(html.contains(#"<th class="regions">Regions</th>"#))
            #expect(html.contains(#"<td class="regions">—</td>"#))
        }

        @Test func historyOmitsTestsColumnWhenNoRunHasTests() throws {
            let html = try page(threeRuns)

            #expect(!html.contains(#"<th class="tests">Tests</th>"#))
        }

        @Test func historyShowsTestsColumnWithGroupCountsFailuresAndLinks() throws {
            let withGroups = HistoryRun(
                folder: "abc1234",
                totals: RunTotals(
                    commit: "abc1234", date: newestDate,
                    tests: TestCounts(total: 917, failed: 1, skipped: 0),
                    files: [
                        FileTotals(
                            relativePath: "Core/Model.swift",
                            lines: LineSummary(count: 10, covered: 9))
                    ],
                    hasTestsPage: true,
                    testGroups: [
                        RunTotals.TestGroup(
                            label: "unit", counts: TestCounts(total: 905, failed: 0, skipped: 0)),
                        RunTotals.TestGroup(
                            label: "smoke", counts: TestCounts(total: 12, failed: 1, skipped: 0)),
                    ]))
            let withoutTests = run("0000001", daysAgo: 1)

            let html = try page([withGroups, withoutTests])

            #expect(html.contains(#"<th class="tests">Tests</th>"#))
            #expect(html.contains(#"href="abc1234/tests.html""#))
            #expect(html.contains("unit 905"))
            #expect(html.contains(#"<span class="failed">smoke 12</span>"#))
            #expect(html.contains(#"<td class="tests">—</td>"#))
        }

        @Test func historyShowsAggregateTestCountsWithoutGroupsAndOmitsLinkWithoutTestsPage() throws
        {
            let countsOnly = HistoryRun(
                folder: "abc1234",
                totals: RunTotals(
                    commit: "abc1234", date: newestDate,
                    tests: TestCounts(total: 42, failed: 2, skipped: 0),
                    files: [
                        FileTotals(
                            relativePath: "Core/Model.swift",
                            lines: LineSummary(count: 10, covered: 9))
                    ],
                    hasTestsPage: false))

            let html = try page([countsOnly])

            #expect(html.contains(#"<th class="tests">Tests</th>"#))
            #expect(html.contains(#"<span class="failed">42 (2 failed)</span>"#))
            #expect(!html.contains(#"href="abc1234/tests.html""#))
        }

        @Test func historyTestsColumnIsOmittedAtPhoneWidth() {
            #expect(
                SiteStylesheet.contents.contains(
                    ".history .date, .history .branches, .history .conditions, .history .tests { display: none; }"
                ))
        }

        @Test func historyTestsLinkUnderlinesOnlyOnHover() {
            #expect(
                SiteStylesheet.contents.contains(".history .tests a { text-decoration: none; }"))
            #expect(
                SiteStylesheet.contents.contains(
                    ".history .tests a:hover { text-decoration: underline; }")
            )
        }

    }
}
