import Foundation
import Testing

@testable import CovaneCore

#if canImport(JavaScriptCore)
    import JavaScriptCore
#endif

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

        @Test func incompleteRunShowsPartialAndIsSkippedByLaterDeltas() throws {
            let oldest = HistoryRun(
                folder: "1111111",
                totals: RunTotals(
                    commit: "1111111", subject: "Complete", date: newestDate - 2 * secondsPerDay,
                    tests: nil,
                    files: [
                        FileTotals(
                            relativePath: "Core/Model.swift",
                            lines: LineSummary(count: 100, covered: 80),
                            regions: CoverageCount(total: 100, covered: 70))
                    ]))
            let partial = HistoryRun(
                folder: "2222222",
                totals: RunTotals(
                    commit: "2222222", subject: "Failing commit",
                    date: newestDate - 1 * secondsPerDay, tests: nil,
                    files: [
                        FileTotals(
                            relativePath: "Core/Model.swift",
                            lines: LineSummary(count: 100, covered: 50),
                            regions: CoverageCount(total: 100, covered: 40))
                    ], incompleteCoverage: true))
            let newest = HistoryRun(
                folder: "3333333",
                totals: RunTotals(
                    commit: "3333333", subject: "Fixed", date: newestDate, tests: nil,
                    files: [
                        FileTotals(
                            relativePath: "Core/Model.swift",
                            lines: LineSummary(count: 100, covered: 90),
                            regions: CoverageCount(total: 100, covered: 75))
                    ]))

            let html = try page([oldest, partial, newest])

            #expect(
                html.contains(
                    #"<td class="lines"><span class="percent low">50.0%</span> "#
                        + #"<span class="change partial" title="Tests failed: coverage may be incomplete">partial</span></td>"#
                ))
            #expect(
                html.contains(
                    #"<td class="regions"><span class="percent low">40.0%</span> "#
                        + #"<span class="change partial" title="Tests failed: coverage may be incomplete">partial</span></td>"#
                ))
            #expect(
                html.contains(
                    #"Failing commit<span class="history-missing-reason history-partial-note">Tests failed: partial coverage</span>"#
                ))
            #expect(
                html.contains(
                    #"<td class="lines"><span class="percent high">90.0%</span> <span class="change up">+10.0</span></td>"#
                ))
            #expect(
                html.contains(
                    #"<td class="regions"><span class="percent medium">75.0%</span> <span class="change up">+5.0</span></td>"#
                ))
        }

        @Test func theHistoryPageStaysOpenAndChartsCoverageInTheMarkup() throws {
            let html = try page(threeRuns)

            #expect(!html.contains("http-equiv=\"refresh\""))
            #expect(html.contains("<svg class=\"coverage-trend\""))
        }

        @Test func theChartPositionsFollowTheRowsInReverseIncludingTiedRuns() throws {
            let html = try page([
                run("bbbbbbb", covered: 7), run("aaaaaaa", covered: 9),
                run("older", daysAgo: 1, covered: 5),
            ])
            #expect(html.contains(#"data-positions="4.00 84.00 164.00""#))
            #expect(html.contains("<title>aaaaaaa · Lines 90.0%"))
            #expect(html.contains(#""ys":[156,80,4]"#))
        }

        @Test func historyHasScriptEnhancedControlsWithAllRowsPresent() throws {
            let html = try page(threeRuns)
            #expect(html.contains(#"class="history-readout" hidden"#))
            #expect(html.contains(#"class="history-pagination" hidden"#))
            #expect(html.contains(#"data-direction="older""#))
            #expect(html.contains(#"data-direction="newer""#))
            #expect(!html.contains("data-page-size"))
        }

        @Test func theDateHeadingIndicatesDescendingOrder() throws {
            let html = try page(threeRuns)
            #expect(
                html.contains(
                    #"<th class="date" aria-sort="descending">Date <span aria-hidden="true">↓</span></th>"#
                ))
        }

        #if canImport(JavaScriptCore)
            @Test(arguments: [
                "plot.key('Home')", "plot.fire('click', {clientX: 4})", "older.fire('click')",
            ])
            func chartAndPaginationRevealAnOlderRun(action: String) throws {
                let context = try FakeHistoryPage.load()
                #expect(context.exception == nil)
                #expect(
                    context.evaluateScript("rows.filter(row => !row.hidden).length").toInt32() == 10
                )
                context.evaluateScript("const initialViews = readout.children")
                context.evaluateScript(action)
                #expect(context.exception == nil)
                #expect(context.evaluateScript("readout.children === initialViews").toBool())
                #expect(context.evaluateScript("readout.children.length").toInt32() == 11)
                #expect(
                    context.evaluateScript(
                        "readout.children.find(view => view.classList.match).children[0].textContent"
                    ).toString() == "run-10")
                #expect(
                    context.evaluateScript("rows.filter(row => !row.hidden).length").toInt32() == 1)
                #expect(
                    context.evaluateScript("plot.attributes['aria-valuenow']").toString() == "1")
                context.evaluateScript("newer.fire('click'); rows[1].fire('focusin')")
                #expect(context.exception == nil)
                #expect(
                    context.evaluateScript(
                        "readout.children.find(view => view.classList.match).children[0].textContent"
                    ).toString() == "run-1")
                #expect(
                    context.evaluateScript("plot.attributes['aria-valuenow']").toString() == "10")
            }

            @Test func theReadoutGivesTheReasonForARunWithoutCoverage() throws {
                let context = try #require(JSContext())
                context.evaluateScript(
                    #"""
                    const Node = {TEXT_NODE: 3};
                    const element = () => ({
                      style: {}, dataset: {}, attributes: {}, classList: { toggle() {} },
                      addEventListener() {},
                      setAttribute(name, value) { this.attributes[name] = value },
                      append() {}, prepend() {},
                      replaceChildren(...children) { this.children = children }
                    });
                    const cells = [
                      {cellIndex: 0, matches: selector => selector === '.lines',
                        querySelector: () => null},
                      {cellIndex: 1, matches: selector => selector === '.regions',
                        querySelector: () => null},
                      {cellIndex: 2, matches: selector => selector === '.branches',
                        querySelector: () => null},
                      {cellIndex: 3, matches: selector => selector === '.conditions',
                        querySelector: () => null}
                    ];
                    const row = element();
                    row.querySelector = selector => ({
                      '.commit a': {textContent: 'abc1234', cloneNode() { return this }},
                      '.unavailable': {textContent: 'Tests failed'}
                    })[selector] ?? {firstChild: null};
                    row.querySelectorAll = () => cells;
                    row.getBoundingClientRect = () => ({height: 0});
                    row.closest = () => ({tHead: {rows: [{cells: [
                      {textContent: 'Lines'}, {textContent: 'Regions'},
                      {textContent: 'Branches'}, {textContent: 'Conditions'}
                    ]}]}});
                    const svg = {...element(), viewBox: {baseVal: {width: 808}},
                      querySelectorAll: () => []};
                    const plot = {...element(), dataset: {positions: '4'}, querySelector: () => svg};
                    const readout = element(), pages = element();
                    pages.querySelector = () => element();
                    const addEventListener = () => {};
                    const document = {
                      querySelector: selector => ({'.trend-data': plot,
                        '.history-readout': readout, '.history-pagination': pages})[selector],
                      querySelectorAll: () => [row], createElement: element,
                      documentElement: {clientHeight: 0},
                      body: {getBoundingClientRect: () => ({height: 0})}
                    };
                    """#)
                context.evaluateScript(EmbeddedWebAssets.Scripts.historySelection)

                #expect(context.exception == nil)
                #expect(
                    context.evaluateScript("readout.children[0].children.length").toInt32() == 3)
                #expect(
                    context.evaluateScript("readout.children[0].children[2].textContent")
                        .toString() == "No coverage data · Tests failed")
                #expect(
                    context.evaluateScript("plot.attributes['aria-valuetext']").toString()
                        == "abc1234 ·  · No coverage data · Tests failed")
            }
        #endif

        @Test func aScriptRewritesTheDatesInTheViewersTimeZone() throws {
            let html = try page(threeRuns)

            #expect(html.contains(#"querySelectorAll("time[datetime]")"#))
            #expect(html.contains("Intl.DateTimeFormat(undefined"))
            #expect(html.contains(#"dateStyle: "short", timeStyle: "short""#))
        }

        @Test func theHistoryPageCarriesTheScriptThatDatesTheChart() throws {
            let html = try HistoryPage(title: "Kit", runs: threeRuns).html

            #expect(html.contains(EmbeddedWebAssets.Scripts.historyDateLabels))
        }

        // The table's page size is measured from the room left beside the flags.
        @Test func theFlagsAreInPlaceBeforeTheTableIsMeasured() throws {
            let html = try HistoryPage(title: "Kit", runs: threeRuns).html

            let flags = try #require(html.range(of: EmbeddedWebAssets.Scripts.historyFlags))
            let table = try #require(html.range(of: EmbeddedWebAssets.Scripts.historySelection))
            #expect(flags.upperBound < table.lowerBound)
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
            #expect(html.withPlainTabs.contains(#"href="3333333/index.html">Coverage</a>"#))
            #expect(
                html.withPlainTabs.contains(#"href="index.html" aria-current="page">History</a>"#))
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

        private func unavailableRun(_ reason: String = "Tests failed") -> HistoryRun {
            HistoryRun(
                folder: "abc1234",
                totals: RunTotals(
                    unavailableBecause: reason, commit: "abc1234", subject: nil, date: newestDate))
        }

        @Test func aRunWithoutCoverageShowsItsReasonEscaped() throws {
            let html = try page([unavailableRun("<b>Tests</b> failed")])

            #expect(
                html.contains(
                    #"<td class="unavailable" colspan="1">&lt;b&gt;Tests&lt;/b&gt; failed</td>"#))
            #expect(
                html.contains(
                    #"<span class="history-missing-reason">&lt;b&gt;Tests&lt;/b&gt; failed</span>"#)
            )
            #expect(!html.contains("%</span>"))
            #expect(html.contains(#"href="abc1234/index.html""#))
        }

        // The narrow layout hides the spanning cell and shows these instead.
        @Test func aRunWithoutCoverageKeepsADashForEachColumnTheReasonSpans() throws {
            let html = try page([unavailableRun(), recordedRun(regions: true, tests: true)])

            #expect(
                html.contains(
                    #"<td class="lines unavailable-gap">—</td><td class="regions unavailable-gap">—</td><td class="unavailable" colspan="3">"#
                ))
            #expect(html.contains(#"<td class="tests unavailable-gap">—</td><td class="subject">"#))
        }

        private func recordedRun(regions: Bool, tests: Bool) -> HistoryRun {
            HistoryRun(
                folder: "recorded",
                totals: RunTotals(
                    commit: "recorded", date: newestDate - secondsPerDay,
                    tests: tests ? TestCounts(total: 2, failed: 0, skipped: 0) : nil,
                    files: [
                        FileTotals(
                            relativePath: "Core/a.c", lines: LineSummary(count: 10, covered: 9),
                            regions: regions ? CoverageCount(total: 4, covered: 3) : nil)
                    ]))
        }

        @Test(arguments: [
            (regions: false, tests: false, span: 1), (regions: true, tests: false, span: 2),
            (regions: false, tests: true, span: 2), (regions: true, tests: true, span: 3),
        ])
        func theReasonSpansTheShownColumns(regions: Bool, tests: Bool, span: Int) throws {
            let html = try page([unavailableRun(), recordedRun(regions: regions, tests: tests)])

            #expect(html.contains("<td class=\"unavailable\" colspan=\"\(span)\">"))
        }

        private func unavailableRunWithTests(total: Int, failed: Int) -> HistoryRun {
            let counts = TestCounts(total: total, failed: failed, skipped: 0)
            return HistoryRun(
                folder: "abc1234",
                totals: RunTotals(
                    commit: "abc1234", date: newestDate, tests: counts, files: [],
                    unavailable: "The package tests failed", hasTestsPage: true,
                    testGroups: [RunTotals.TestGroup(label: "unit", counts: counts)]))
        }

        @Test func aRunWithoutCoverageKeepsItsRecordedTestResultsBesideTheReason() throws {
            let html = try page([unavailableRunWithTests(total: 12, failed: 1)])

            #expect(
                html.contains(
                    #"<td class="unavailable" colspan="1">The package tests failed</td><td class="tests">"#
                ))
            #expect(html.contains(#"<span class="failed">unit 12</span>"#))
        }

        @Test func theReasonCoversTheTestsColumnWhenNoTestsRan() throws {
            let html = try page([unavailableRunWithTests(total: 0, failed: 0)])

            #expect(html.contains(#"<td class="tests unavailable-gap">"#))
            #expect(html.contains(#"<td class="unavailable" colspan="2">"#))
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
                html.withPlainTabs.contains(#"href="abc1234/tests.html">Tests</a>"#)
                    == (hasTestsPage == true))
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
            #expect(html.contains(#"class="trend-lines trend-gap""#))
        }

        @Test func historyLegendDescribesMissingCoverageAsDashed() throws {
            let html = try page(threeRuns)

            #expect(html.contains("Dashed: no data"))
            #expect(!html.contains("Red marks: no data"))
        }

        @Test func theHistoryLegendKeysEachRecordedMetricWithASwatch() throws {
            let html = try page(threeRuns)

            #expect(html.contains(#"<span class="swatch trend-lines-swatch"></span>Lines"#))
            #expect(!html.contains("trend-branches-swatch"))
            #expect(!html.contains("trend-conditions-swatch"))
        }

        @Test func theHistoryHeaderOmitsTheCommitCountSummary() throws {
            let html = try page(threeRuns)
            #expect(!html.contains(#"<p class="totals">"#))
            #expect(html.contains("<title>History · Kit</title>"))
        }

        // Only the message has free length, so its spare width falls at the page edge.
        @Test func theCommitMessageIsTheLastColumn() throws {
            let html = try page(threeRuns)

            #expect(html.contains(#"<th>Commit</th><th class="date""#))
            #expect(html.contains(#"<th class="lines">Lines</th><th class="message">Message</th>"#))
            #expect(html.contains(#"</time></td><td class="lines">"#))
            #expect(html.contains(#"</td><td class="subject">"#))
            #expect(html.contains(#"</td></tr>"#))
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

        @Test func historyKeepsTheSeparatorOutsideEachTestGroup() throws {
            let counts = TestCounts(total: 12, failed: 1, skipped: 0)
            let grouped = HistoryRun(
                folder: "abc1234",
                totals: RunTotals(
                    commit: "abc1234", date: newestDate, tests: counts, files: [],
                    testGroups: [
                        RunTotals.TestGroup(label: "unit", counts: counts),
                        RunTotals.TestGroup(label: "smoke", counts: counts),
                    ]))

            let html = try page([grouped])

            #expect(
                html.contains(
                    #"<span class="group"><span class="failed">unit 12</span></span>&nbsp;· "#
                        + #"<span class="group"><span class="failed">smoke 12</span></span>"#))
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

        @Test func defaultCoverageAndHeaderTabsSkipNewerUnavailableRun() throws {
            let previous = HistoryRun(
                folder: "1111111",
                totals: RunTotals(
                    commit: "1111111", date: newestDate - secondsPerDay,
                    tests: TestCounts(total: 12, failed: 0, skipped: 0),
                    files: [
                        FileTotals(
                            relativePath: "Core/Model.swift",
                            lines: LineSummary(count: 10, covered: 9))
                    ],
                    hasTestsPage: true))
            let unavailable = unavailableRunWithTests(total: 0, failed: 0)

            let history = try HistoryPage(title: "Kit", runs: [previous, unavailable])
            let html = history.html.withCompactHTMLLayout

            #expect(history.newestRunFolder == "abc1234")
            #expect(history.defaultCoverageRunFolder == "1111111")
            #expect(html.withPlainTabs.contains(#"href="1111111/index.html">Coverage</a>"#))
            #expect(html.withPlainTabs.contains(#"href="1111111/tests.html">Tests</a>"#))
        }

        @Test func defaultCoverageAcceptsPartialCoverageRun() throws {
            let partial = HistoryRun(
                folder: "2222222",
                totals: RunTotals(
                    commit: "2222222", date: newestDate - secondsPerDay,
                    tests: TestCounts(total: 10, failed: 1, skipped: 0),
                    files: [
                        FileTotals(
                            relativePath: "Core/Model.swift",
                            lines: LineSummary(count: 10, covered: 6))
                    ],
                    hasTestsPage: true, incompleteCoverage: true))
            let unavailable = unavailableRun("The package tests did not run")

            let history = try HistoryPage(title: "Kit", runs: [partial, unavailable])
            let html = history.html.withCompactHTMLLayout

            #expect(history.defaultCoverageRunFolder == "2222222")
            #expect(html.withPlainTabs.contains(#"href="2222222/index.html">Coverage</a>"#))
            #expect(html.withPlainTabs.contains(#"href="2222222/tests.html">Tests</a>"#))
        }

        @Test func headerTestsTabTargetsNewestRunWithTestResultsWhenDifferentFromCoverage() throws {
            let withCoverage = HistoryRun(
                folder: "1111111",
                totals: RunTotals(
                    commit: "1111111", date: newestDate - secondsPerDay,
                    tests: TestCounts(total: 12, failed: 0, skipped: 0),
                    files: [
                        FileTotals(
                            relativePath: "Core/Model.swift",
                            lines: LineSummary(count: 10, covered: 9))
                    ],
                    hasTestsPage: true))
            let failedWithTests = unavailableRunWithTests(total: 12, failed: 2)

            let history = try HistoryPage(title: "Kit", runs: [withCoverage, failedWithTests])
            let html = history.html.withCompactHTMLLayout

            #expect(history.defaultCoverageRunFolder == "1111111")
            #expect(html.withPlainTabs.contains(#"href="1111111/index.html">Coverage</a>"#))
            #expect(html.withPlainTabs.contains(#"href="abc1234/tests.html">Tests</a>"#))
        }

        @Test func defaultCoverageFallsBackToNewestWhenAllRunsAreUnavailable() throws {
            let older = HistoryRun(
                folder: "1111111",
                totals: RunTotals(
                    unavailableBecause: "Tests failed", commit: "1111111", subject: nil,
                    date: newestDate - secondsPerDay))
            let newer = unavailableRun("The package tests did not run")

            let history = try HistoryPage(title: "Kit", runs: [older, newer])

            #expect(history.defaultCoverageRunFolder == "abc1234")
            #expect(
                history.html.withCompactHTMLLayout.withPlainTabs.contains(
                    #"href="abc1234/index.html">Coverage</a>"#))
        }

        @Test func latestRunMetadataRecordsNewestRunAndRoundTripsJSON() throws {
            let older = run("1111111", daysAgo: 1)
            let newer = unavailableRun("The package tests did not run")

            let history = try HistoryPage(title: "Kit", runs: [older, newer])
            let latest = history.latestRun

            #expect(
                latest
                    == LatestRun(
                        folder: "abc1234", commit: "abc1234",
                        unavailable: "The package tests did not run"))
            let decoded = try LatestRun(json: try latest.json())
            #expect(decoded == latest)
        }
    }
}
