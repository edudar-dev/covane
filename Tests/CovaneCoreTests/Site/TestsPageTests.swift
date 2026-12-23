import Foundation
import Testing

@testable import CovaneCore

#if canImport(JavaScriptCore)
    import JavaScriptCore
#endif

extension Site {
    @Suite struct TestsPageTests {
        private func page(_ cases: [TestResults.TestCase], title: String = "Coverage") -> String {
            TestsPage(title: title, results: TestResults(cases: cases)).html
        }

        private func testCase(
            _ suite: String, _ name: String, _ outcome: TestResults.Outcome = .passed,
            seconds: Double? = 0.002
        ) -> TestResults.TestCase {
            TestResults.TestCase(suite: suite, name: name, seconds: seconds, outcome: outcome)
        }

        private var failing: TestResults.TestCase {
            testCase(
                "PathTests", "rejectsEmpty()",
                .failed(message: "Expected <a> & b", details: "Path.swift:12"))
        }

        @Test func theCardsCountEveryOutcomeWithoutADuplicateHeaderSummary() {
            let html = page([
                testCase("PathTests", "joins()"), failing,
                testCase("FieldTests", "onLinux()", .skipped(message: "")),
            ])

            #expect(html.contains("1 failed · 1 skipped"))
            #expect(html.contains("1<span> / 3</span>"))
            #expect(!html.contains(#"<p class="totals">"#))
        }

        @Test func aSingleTestShowsItsOutcomeInTheCards() {
            let html = page([testCase("PathTests", "joins()")])
            #expect(html.contains("1<span> / 1</span>"))
            #expect(html.contains("0 failed · 0 skipped"))
        }

        @Test func theHeaderShowsBothTabsWithTestsSelected() {
            let html = page([])

            #expect(html.withPlainTabs.contains(#"<a href="index.html">Coverage</a>"#))
            #expect(
                html.withPlainTabs.contains(#"<a href="tests.html" aria-current="page">Tests</a>"#))
        }

        @Test func failuresComeFirstWithTheirEscapedMessageAndDetails() throws {
            let html = page([testCase("PathTests", "joins()"), failing])
            let failures = try #require(html.range(of: #"<section class="failures">"#))
            let suites = try #require(html.range(of: #"<details class="suite""#))

            #expect(failures.lowerBound < suites.lowerBound)
            #expect(html.contains("Expected &lt;a&gt; &amp; b"))
            #expect(html.contains("<pre>Path.swift:12</pre>"))
        }

        @Test func eachFailedCaseLinksToItsFailure() {
            let html = page([testCase("PathTests", "joins()"), failing])

            #expect(html.contains(#"<article class="failure" id="failure-1">"#))
            #expect(
                html.contains(
                    ##"<li class="failed" id="test-1"><a href="#failure-1">rejectsEmpty()</a> "##))
        }

        @Test func withoutFailuresThereIsNoFailureSection() {
            let html = page([testCase("PathTests", "joins()")])
            #expect(!html.contains(#"class="failures""#))
            #expect(html.contains("All tests passed."))
            #expect(html.contains("No tests match the filters."))
        }

        @Test func eachSuiteFoldsOutItsCasesWithOutcomeAndTime() {
            let html = page([
                testCase("PathTests", "joins()"), testCase("PathTests", "splits()", seconds: 1.5),
                testCase("FieldTests", "onLinux()", .skipped(message: "Needs Linux"), seconds: nil),
            ]).withCompactHTMLLayout

            #expect(html.contains(#"<details class="suite"><summary>PathTests"#))
            #expect(
                html.contains(
                    #"<li class="passed" id="test-0">joins() <span class="time">2 ms</span></li>"#))
            #expect(html.contains(#"<span class="time">1.50 s</span>"#))
            #expect(
                html.contains(
                    #"<li class="skipped" id="test-2">onLinux() <span class="reason">Needs Linux</span></li>"#
                ))
        }

        @Test func theFirstStandaloneSuiteStartsOpenWhenAllPass() {
            let html = page([
                testCase("Zebra", "last()"), testCase("Alpha", "first()"),
            ]).withCompactHTMLLayout

            #expect(html.contains(#"<details class="suite" open><summary>Alpha"#))
            #expect(html.contains(#"<details class="suite"><summary>Zebra"#))
        }

        @Test func theFirstNonemptyGroupSuppliesTheInitialPath() throws {
            let empty = Data(#"<testsuite/>"#.utf8)
            let first = Data(#"<testsuite name="First"><testcase name="passes"/></testsuite>"#.utf8)
            let second = Data(
                #"<testsuite name="Second"><testcase name="passes"/></testsuite>"#.utf8)
            let results = try TestResults(merging: [
                TestResults(junitXML: empty, label: "empty"),
                TestResults(junitXML: first, label: "unit"),
                TestResults(junitXML: second, label: "smoke"),
            ])
            let html = TestsPage(title: "Kit", results: results).html.withCompactHTMLLayout

            #expect(html.contains(#"<details class="suite" open><summary>First"#))
            #expect(html.contains(#"<details class="suite"><summary>Second"#))
        }

        @Test func aSuiteWithAFailureStartsOpen() {
            #expect(
                page([failing]).withCompactHTMLLayout.contains(
                    #"<details class="suite" open><summary>PathTests"#))
        }

        @Test func theTitleIsEscaped() {
            #expect(
                page([], title: "Kit & Tools").contains("<title>Tests · Kit &amp; Tools</title>"))
        }

        @Test func theTitleIncludesCommitAndMessageWhenSupplied() {
            let html = TestsPage(
                title: "Kit", results: TestResults(cases: []),
                run: ReportHeader(commit: "abcdef123456", subject: "Add tests")
            ).html

            #expect(html.contains("<title>Tests · abcdef1 · Add tests · Kit</title>"))
        }

        private func groupedResults() throws -> TestResults {
            let passed = Data(
                "<testsuite name=\"Shared\"><testcase name=\"passes\"/></testsuite>".utf8)
            let failed = Data(
                "<testsuite name=\"Shared\"><testcase name=\"fails\"><failure message=\"broken\"/></testcase></testsuite>"
                    .utf8)
            return try TestResults(merging: [
                TestResults(junitXML: passed, label: "unit & fast"),
                TestResults(junitXML: failed, label: "smoke"),
            ])
        }

        @Test func groupedTestsLeadWithCombinedCounts() throws {
            let html = TestsPage(title: "Kit", results: try groupedResults()).html
            #expect(html.contains("<h2>unit &amp; fast</h2>"))
            #expect(html.contains("<h2>smoke</h2>"))
            let total = try #require(html.range(of: #"data-summary-group="all""#))
            let group = try #require(html.range(of: #"data-summary-group="0""#))
            try #require(total.lowerBound < group.lowerBound)
            let summary = html[total.upperBound..<group.lowerBound]
            #expect(summary.contains("1<span> / 2</span>"))
            #expect(summary.contains("1 failed · 0 skipped"))
        }

        @Test func testFiltersIdentifyGroupsAndFailedCases() throws {
            let html = TestsPage(title: "Kit", results: try groupedResults()).html
            #expect(html.contains("type=\"search\""))
            #expect(html.contains("data-group-filter=\"1\""))
            #expect(html.contains("Failed only"))
            #expect(html.contains("data-test-group=\"1\""))
            #expect(html.contains("data-outcome=\"failed\""))
        }

        @Test func groupTabsCapitalizeTheInitialWithoutChangingGroupIdentity() throws {
            let xml = Data(#"<testsuite><testcase name="example"/></testsuite>"#.utf8)
            let results = try TestResults(merging: [
                TestResults(junitXML: xml, label: "unit & fast"),
                TestResults(junitXML: xml, label: "smoke"),
                TestResults(junitXML: xml, label: "iOS & API"),
                TestResults(junitXML: xml, label: "alreadyUPPER"),
            ])
            let html = TestsPage(title: "Kit", results: results).html

            #expect(
                html.contains(
                    #"data-group-filter="0" aria-pressed="false">Unit &amp; fast</button>"#))
            #expect(html.contains(#"data-group-filter="1" aria-pressed="false">Smoke</button>"#))
            #expect(
                html.contains(#"data-group-filter="2" aria-pressed="false">IOS &amp; API</button>"#)
            )
            #expect(
                html.contains(#"data-group-filter="3" aria-pressed="false">AlreadyUPPER</button>"#))
            #expect(html.contains(#"data-summary-group="2" aria-label="iOS &amp; API""#))
            #expect(html.contains("<h2>alreadyUPPER</h2>"))
        }

        @Test func failedOnlyIsALabelledCheckboxSeparateFromGroupChoices() throws {
            let html = TestsPage(title: "Kit", results: try groupedResults()).html
            #expect(
                html.contains(
                    #"<label class="failed-only"><input type="checkbox" id="failed-only"> Failed only</label>"#
                ))
            #expect(!html.contains(#"<button type="button" id="failed-only""#))
        }

        @Test func suitesWithTheSameNameStayInTheirGroups() throws {
            let html = TestsPage(title: "Kit", results: try groupedResults()).html
            #expect(html.components(separatedBy: "<summary>Shared").count == 3)
        }

        @Test func summariesIncludeNamedGroupOutcomes() throws {
            let results = try groupedResults()
            let groups = results.groups.map {
                RunTotals.TestGroup(label: $0.label, counts: $0.counts)
            }
            let markdown = JobSummary(
                files: [], tests: results.counts, commit: nil, testGroups: groups
            )
            .markdown
            #expect(markdown.contains("unit & fast: 1 passed, 0 failed, 0 skipped"))
            #expect(markdown.contains("smoke: 0 passed, 1 failed, 0 skipped"))
        }

        @Test func matchingCasesInDifferentGroupsBothContributeToTheTotalCard() throws {
            let xml = Data("<testsuite><testcase name=\"same\"/></testsuite>".utf8)
            let results = try TestResults(merging: [
                TestResults(junitXML: xml, label: "unit"),
                TestResults(junitXML: xml, label: "smoke"),
            ])
            let html = TestsPage(title: "Kit", results: results).html
            #expect(html.contains("2<span> / 2</span>"))
            #expect(html.contains("0 failed · 0 skipped"))
            #expect(results.groups.map(\.counts.total) == [1, 1])
        }

        @Test func groupFailureLinksRemainUniqueWithInterleavedInputs() throws {
            let xml = Data(
                "<testsuite><testcase name=\"same\"><failure message=\"broken\"/></testcase></testsuite>"
                    .utf8)
            let results = try TestResults(merging: [
                TestResults(junitXML: xml, label: "unit"),
                TestResults(junitXML: xml, label: "smoke"),
                TestResults(junitXML: xml, label: "unit"),
            ])
            let html = TestsPage(title: "Kit", results: results).html
            for index in results.cases.indices {
                #expect(html.components(separatedBy: "id=\"failure-\(index)\"").count == 2)
                #expect(html.components(separatedBy: "href=\"#failure-\(index)\"").count == 2)
            }
        }

        @Test func emptyResultsShowTheEmptyState() {
            let html = page([])

            #expect(html.contains("<h2>No test results</h2>"))
            #expect(html.contains(#"<p class="reason">The run reported no test cases.</p>"#))
        }

        @Test func emptyResultsGiveTheEscapedReasonTheyAreMissing() {
            let html = TestsPage(
                title: "Kit", results: TestResults(cases: []),
                missingResultsReason: "<Tests> did not run"
            ).html

            #expect(html.contains(#"<p class="reason">&lt;Tests&gt; did not run</p>"#))
        }

        @Test func emptyResultsShowNoSummary() {
            #expect(!page([]).contains("Tests passed"))
        }

        @Test func emptyResultsAreNotComparedWithABaseline() {
            let baselineTests = TestCounts(total: 3, failed: 0, skipped: 0)
            let baseline = RunTotals(
                commit: "abc1234", date: Date(timeIntervalSince1970: 0), tests: baselineTests,
                files: [])
            let html = TestsPage(
                title: "Kit", results: TestResults(cases: []), baseline: baseline
            ).html

            #expect(!html.contains("since baseline"))
        }

        @Test func failedCaseWithoutDetailsOmitsPreElement() {
            let html = page([
                testCase("PathTests", "fails()", .failed(message: "Boom", details: ""))
            ])

            #expect(html.contains("<p>Boom</p>"))
            #expect(!html.contains("<pre>"))
        }

        @Test func skippedReasonIsEscaped() {
            let html = page([
                testCase("FieldTests", "onLinux()", .skipped(message: "Needs <Linux> & macOS"))
            ])

            #expect(html.contains(#"<span class="reason">Needs &lt;Linux&gt; &amp; macOS</span>"#))
        }

        @Test func headerIncludesCommitSubjectAndHistoryTabWhenProvided() {
            let html = TestsPage(
                title: "Kit",
                results: TestResults(cases: []),
                run: ReportHeader(
                    commit: "abcdef123456", subject: "Fix bug", historyPath: "history.html")
            ).html

            #expect(html.contains("abcdef1"))
            #expect(html.contains("Fix bug"))
            #expect(html.withPlainTabs.contains(#"<a href="history.html">History</a>"#))
        }

        @Test func cardsOmitDurationWhenOnlyCaseTimingsAreAvailable() throws {
            let timed = Data(
                #"<testsuite><testcase name="a" time="0.25"/><testcase name="b" time="1.25"/></testsuite>"#
                    .utf8)
            let untimed = Data(#"<testsuite><testcase name="c"/></testsuite>"#.utf8)
            let results = TestResults(merging: [
                try TestResults(junitXML: timed, label: "unit"),
                try TestResults(junitXML: untimed, label: "smoke"),
            ])

            let html = TestsPage(title: "Kit", results: results).html

            #expect(!html.contains(#"class="duration""#))
            #expect(html.contains("1.50 s") == false)
        }

        @Test func cardsKeepCountChangesAndNewGroupsWithoutCaseDurationDeltas() throws {
            let unitXML = Data(
                #"<testsuite><testcase name="a" time="0.8"/><testcase name="b" time="0.8"/><testcase name="c" time="0.2"/></testsuite>"#
                    .utf8)
            let smokeXML = Data(#"<testsuite><testcase name="s" time="0.6"/></testsuite>"#.utf8)
            let results = TestResults(merging: [
                try TestResults(junitXML: unitXML, label: "unit"),
                try TestResults(junitXML: smokeXML, label: "smoke"),
            ])
            let baseline = RunTotals(
                commit: "0000001", date: Date(timeIntervalSince1970: 1_700_000_000),
                tests: TestCounts(total: 1, failed: 0, skipped: 0), files: [],
                testGroups: [
                    RunTotals.TestGroup(
                        label: "unit", counts: TestCounts(total: 1, failed: 0, skipped: 0),
                        seconds: 1.4)
                ])

            let html = TestsPage(title: "Kit", results: results, baseline: baseline).html

            #expect(html.contains(#"<span class="change up">+2</span>"#))
            #expect(!html.contains(#"class="duration""#))
            #expect(!html.contains("0.4 s slower"))
            #expect(html.contains(#"<span class="change new">new</span>"#))
            #expect(html.contains(#"<span class="change up">+3</span>"#))
        }

        @Test func cardCountsGroupDigitsForAllOutcomes() {
            let passed = Array(repeating: testCase("Suite", "passes()"), count: 1_693)
            let failed = Array(
                repeating: testCase("Suite", "fails()", .failed(message: "Boom", details: "")),
                count: 1_002)
            let skipped = Array(
                repeating: testCase("Suite", "skips()", .skipped(message: "")), count: 1_234)
            let html = page(passed + failed + skipped)

            #expect(html.contains("1,693<span> / 3,929</span>"))
            #expect(html.contains("1,002 failed · 1,234 skipped"))
        }

        @Test func durationsOverAMinuteFormatAsMinutesAndHours() {
            let html = page([
                testCase("Suite", "minute()", seconds: 75.28),
                testCase("Suite", "hours()", seconds: 8_198.0),
            ])

            #expect(html.contains(#"<span class="time">1m 15s</span>"#))
            #expect(html.contains(#"<span class="time">2h 16m</span>"#))
        }

        @Test func testSummariesHaveSelectableScopesAndSuiteHeading() {
            let html = page([testCase("PathTests", "joins()")])
            #expect(html.contains(#"data-summary-group="all""#))
            #expect(html.contains(#"data-summary-group="0""#))
            #expect(html.contains("<h2>Test suites</h2>"))
        }

        @Test func dotSeparatedSuitesGroupUnderAPackageWithTotalCount() throws {
            let html = page([
                testCase("WorkspaceKitTests.MainWindowTests", "opens()"),
                testCase("WorkspaceKitTests.MainWindowTests", "closes()"),
                testCase("WorkspaceKitTests.TabDragTests", "reorders()"),
            ]).withCompactHTMLLayout

            let packageRange = try #require(
                html.range(
                    of:
                        #"<details class="package" open><summary>WorkspaceKitTests <span class="count">3</span></summary>"#
                )
            )
            let firstSuiteRange = try #require(
                html.range(
                    of:
                        #"<details class="suite" open><summary>MainWindowTests <span class="count">2</span></summary>"#
                )
            )
            let secondSuiteRange = try #require(
                html.range(
                    of:
                        #"<details class="suite"><summary>TabDragTests <span class="count">1</span></summary>"#
                )
            )
            #expect(packageRange.upperBound <= firstSuiteRange.lowerBound)
            #expect(firstSuiteRange.upperBound < secondSuiteRange.lowerBound)
            #expect(!html.contains("<summary>WorkspaceKitTests.MainWindowTests"))
        }

        @Test func doubleColonSeparatedSuitesGroupUnderAPackageWithTotalCount() throws {
            let html = page([
                testCase("agburn::rust_aggregate", "sums_tokens"),
                testCase("agburn::rust_cli", "parses_flags"),
                testCase("agburn::rust_cli", "prints_help"),
            ]).withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<details class="package" open><summary>agburn <span class="count">3</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite" open><summary>rust_aggregate <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>rust_cli <span class="count">2</span></summary>"#
                ))
        }

        @Test func standaloneSuitesRenderDirectlyWithoutAPackageWrapperAfterPackages() throws {
            let html = page([
                testCase("smoke", "boots()"),
                testCase("WorkspaceKitTests.MainWindowTests", "opens()"),
            ]).withCompactHTMLLayout

            let smokeRange = try #require(
                html.range(
                    of:
                        #"<details class="suite"><summary>smoke <span class="count">1</span></summary>"#
                )
            )
            let packageRange = try #require(
                html.range(
                    of:
                        #"<details class="package" open><summary>WorkspaceKitTests <span class="count">1</span></summary>"#
                )
            )
            #expect(packageRange.upperBound < smokeRange.lowerBound)
            #expect(html.components(separatedBy: #"<details class="package""#).count == 2)
        }

        @Test func failureInNestedSuiteOpensPackageAndFailingSuiteOnly() {
            let html = page([
                testCase("WorkspaceKitTests.PassingTests", "works()"),
                testCase(
                    "WorkspaceKitTests.FailingTests", "breaks()",
                    .failed(message: "Boom", details: "File.swift:10")),
            ]).withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<details class="package" open><summary>WorkspaceKitTests <span class="count">2</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>PassingTests <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite" open><summary>FailingTests <span class="count">1</span></summary>"#
                ))
            #expect(html.contains("<h3>WorkspaceKitTests.FailingTests · breaks()</h3>"))
        }

        @Test func multiLevelDotSeparatedSuitesNestBelowTopLevel() throws {
            let html = page([
                testCase("CovaneCoreTests.Coverage.LineCoverageTests", "a()"),
                testCase("CovaneCoreTests.Coverage.LineCoverageTests", "b()"),
                testCase("CovaneCoreTests.Coverage.BranchCoverageTests", "c()"),
                testCase("CovaneCoreTests.Site.TestsPageTests", "d()"),
            ]).withCompactHTMLLayout

            let top = try #require(
                html.range(
                    of:
                        #"<details class="package" open><summary>CovaneCoreTests <span class="count">4</span></summary>"#
                ))
            let coverage = try #require(
                html.range(
                    of:
                        #"<details class="package" open><summary>Coverage <span class="count">3</span></summary>"#
                ))
            let line = try #require(
                html.range(
                    of:
                        #"<details class="suite"><summary>LineCoverageTests <span class="count">2</span></summary>"#
                ))
            let branch = try #require(
                html.range(
                    of:
                        #"<details class="suite" open><summary>BranchCoverageTests <span class="count">1</span></summary>"#
                ))
            let site = try #require(
                html.range(
                    of:
                        #"<details class="package"><summary>Site <span class="count">1</span></summary>"#
                ))

            #expect(top.upperBound <= coverage.lowerBound)
            #expect(coverage.upperBound <= branch.lowerBound)
            #expect(branch.upperBound < line.lowerBound)
            #expect(top.upperBound <= site.lowerBound)
            #expect(coverage.upperBound < site.lowerBound)
            #expect(!html.contains("<summary>Coverage.LineCoverageTests"))
            #expect(html.components(separatedBy: "<!doctype html>").count == 2)
        }

        @Test func multiLevelDoubleColonSuitesNestBelowTopLevel() throws {
            let html = page([
                testCase("agburn::core::parser", "parses()"),
                testCase("agburn::core::lexer", "lexes()"),
                testCase("agburn::cli::args", "reads()"),
            ]).withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<details class="package" open><summary>agburn <span class="count">3</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="package"><summary>core <span class="count">2</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>parser <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>lexer <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="package" open><summary>cli <span class="count">1</span></summary>"#
                ))
            #expect(html.contains(#"<details class="suite" open><summary>args"#))
        }

        @Test func failureInDeeplyNestedSuiteOpensOnlyAncestors() {
            let html = page([
                testCase("CovaneCoreTests.Coverage.PassingTests", "works()"),
                testCase(
                    "CovaneCoreTests.Coverage.FailingTests", "breaks()",
                    .failed(message: "Boom", details: "File.swift:10")),
                testCase("CovaneCoreTests.Site.OtherTests", "alsoWorks()"),
            ]).withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<details class="package" open><summary>CovaneCoreTests <span class="count">3</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="package" open><summary>Coverage <span class="count">2</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite" open><summary>FailingTests <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>PassingTests <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="package"><summary>Site <span class="count">1</span></summary>"#
                ))
        }

        @Test func parentSuiteWithBothDirectCasesAndSubsuitesRendersBoth() throws {
            let html = page([
                testCase("CovaneCoreTests", "topLevel()"),
                testCase("CovaneCoreTests.Coverage", "nested()"),
            ]).withCompactHTMLLayout

            let top = try #require(
                html.range(
                    of:
                        #"<details class="package" open><summary>CovaneCoreTests <span class="count">2</span></summary>"#
                ))
            let topCase = try #require(
                html.range(of: #"<li class="passed" id="test-0">topLevel() "#))
            let nested = try #require(
                html.range(
                    of:
                        #"<details class="suite" open><summary>Coverage <span class="count">1</span></summary>"#
                ))
            #expect(top.upperBound <= topCase.lowerBound)
            #expect(topCase.upperBound < nested.lowerBound)
        }

        @Test func packagesSortBeforeSuitesAndAlphabeticallyAtEveryLevel() throws {
            let html = page([
                testCase("ZebraSuite", "z()"),
                testCase("CovaneCoreTests.TimeOptionsTests", "t()"),
                testCase("CovaneCoreTests.Site.TemplateRendererTests", "r()"),
                testCase("CovaneCoreTests.Site.CoverageSiteTests", "c()"),
                testCase("CovaneCoreTests.AlphaSuite", "a()"),
                testCase("agburn.cli", "cli()"),
                testCase("appleSuite", "app()"),
            ]).withCompactHTMLLayout

            let agburn = try #require(
                html.range(of: #"<details class="package" open><summary>agburn"#))
            let covane = try #require(
                html.range(of: #"<details class="package"><summary>CovaneCoreTests"#))
            let site = try #require(
                html.range(of: #"<details class="package"><summary>Site"#))
            let coverageSite = try #require(
                html.range(of: #"<details class="suite"><summary>CoverageSiteTests"#))
            let templateRenderer = try #require(
                html.range(of: #"<details class="suite"><summary>TemplateRendererTests"#))
            let alpha = try #require(
                html.range(of: #"<details class="suite"><summary>AlphaSuite"#))
            let timeOptions = try #require(
                html.range(of: #"<details class="suite"><summary>TimeOptionsTests"#))
            let apple = try #require(
                html.range(of: #"<details class="suite"><summary>appleSuite"#))
            let zebra = try #require(
                html.range(of: #"<details class="suite"><summary>ZebraSuite"#))

            // Top level: packages (agburn, CovaneCoreTests) before suites (appleSuite, ZebraSuite).
            #expect(agburn.upperBound < covane.lowerBound)
            #expect(covane.upperBound < apple.lowerBound)
            #expect(apple.upperBound < zebra.lowerBound)
            // Inside CovaneCoreTests: package (Site) before suites (AlphaSuite, TimeOptionsTests).
            #expect(site.upperBound < alpha.lowerBound)
            #expect(alpha.upperBound < timeOptions.lowerBound)
            // Inside Site: suites sorted alphabetically.
            #expect(coverageSite.upperBound < templateRenderer.lowerBound)
        }

        @Test func casesWithinASuiteSortAlphabetically() throws {
            let html = page([
                testCase("TemplateRendererTests", "throwsOnInvalidSyntax()"),
                testCase("TemplateRendererTests", "IgnoresComments()"),
                testCase("TemplateRendererTests", "embeddedTemplatesParse()"),
                testCase("TemplateRendererTests", "BooleanSection()"),
                testCase("TemplateRendererTests", "alpha()"),
            ]).withCompactHTMLLayout

            let alpha = try #require(html.range(of: #"<li class="passed" id="test-4">alpha() "#))
            let boolean = try #require(
                html.range(of: #"<li class="passed" id="test-3">BooleanSection() "#))
            let embedded = try #require(
                html.range(of: #"<li class="passed" id="test-2">embeddedTemplatesParse() "#))
            let ignores = try #require(
                html.range(of: #"<li class="passed" id="test-1">IgnoresComments() "#))
            let throwsTest = try #require(
                html.range(of: #"<li class="passed" id="test-0">throwsOnInvalidSyntax() "#))

            #expect(alpha.upperBound < boolean.lowerBound)
            #expect(boolean.upperBound < embedded.lowerBound)
            #expect(embedded.upperBound < ignores.lowerBound)
            #expect(ignores.upperBound < throwsTest.lowerBound)
        }

        #if canImport(JavaScriptCore)
            @Test func searchFilterKeepsFailingCaseInIntermediatePackageVisible() throws {
                let state = try runTestsFilter(query: "failingCase", failedOnly: false)
                #expect(state.noMatchesHidden)
                #expect(state.sectionHidden == false)
                #expect(state.topPackageHidden == false)
                #expect(state.topPackageOpen == true)
                #expect(state.parentPackageHidden == false)
                #expect(state.parentPackageOpen == true)
                #expect(state.failingCaseHidden == false)
                #expect(state.childSuiteHidden == true)
                #expect(state.passingCaseHidden == true)
            }

            @Test func failedOnlyFilterKeepsFailingCaseInIntermediatePackageVisible() throws {
                let state = try runTestsFilter(query: "", failedOnly: true)
                #expect(state.sectionHidden == false)
                #expect(state.topPackageHidden == false)
                #expect(state.topPackageOpen == true)
                #expect(state.parentPackageHidden == false)
                #expect(state.parentPackageOpen == true)
                #expect(state.failingCaseHidden == false)
                #expect(state.childSuiteHidden == true)
                #expect(state.passingCaseHidden == true)
            }

            @Test func unmatchedSearchDisplaysEmptyState() throws {
                let state = try runTestsFilter(query: "unmatched", failedOnly: false)
                #expect(state.sectionHidden)
                #expect(!state.noMatchesHidden)
                #expect(state.noMatchesMessage == "No tests match the filters.")
            }

            @Test func failedOnlyOnPassingScopeShowsPassingMessage() throws {
                let state = try runTestsFilter(
                    query: "", failedOnly: true, group: "unit", allPassing: true)
                #expect(!state.noMatchesHidden)
                #expect(state.noMatchesMessage == "All tests passed.")
            }

            @Test func failedOnlyWithUnmatchedSearchShowsNoMatchesEvenWhenPassing() throws {
                let state = try runTestsFilter(
                    query: "unmatched", failedOnly: true, allPassing: true)
                #expect(!state.noMatchesHidden)
                #expect(state.noMatchesMessage == "No tests match the filters.")
            }

            @Test func groupSelectionChangesHeadlineAndReturningToAllRestoresIt() throws {
                let scoped = try runTestsFilter(query: "", failedOnly: false, group: "unit")
                #expect(scoped.aggregateHidden)
                #expect(!scoped.groupSummaryHidden)
                let all = try runTestsFilter(query: "", failedOnly: false, group: "all")
                #expect(!all.aggregateHidden)
                #expect(all.groupSummaryHidden)
            }

            private struct FilterState {
                let aggregateHidden: Bool
                let groupSummaryHidden: Bool
                let noMatchesHidden: Bool
                let noMatchesMessage: String
                let sectionHidden: Bool
                let topPackageHidden: Bool
                let topPackageOpen: Bool
                let parentPackageHidden: Bool
                let parentPackageOpen: Bool
                let failingCaseHidden: Bool
                let childSuiteHidden: Bool
                let passingCaseHidden: Bool
            }

            private func runTestsFilter(
                query: String, failedOnly: Bool, group: String? = nil, allPassing: Bool = false
            ) throws -> FilterState {
                let context = try #require(JSContext())
                var scriptError: String?
                context.exceptionHandler = { _, value in
                    scriptError = value?.toString()
                }
                let harness = #"""
                    function makeElement(tag, classes, attrs, text) {
                      const classSet = new Set(classes || []);
                      const listeners = {};
                      const el = {
                        tagName: tag.toUpperCase(),
                        classes: classSet,
                        classList: { contains: c => classSet.has(c) },
                        dataset: Object.assign({}, (attrs && attrs.dataset) || {}),
                        attributes: Object.assign({}, attrs || {}),
                        textContent: text || '',
                        hidden: false,
                        open: false,
                        value: '',
                        checked: false,
                        children: [],
                        parentElement: null,
                        append(child) {
                          child.parentElement = el;
                          el.children.push(child);
                          return child;
                        },
                        setAttribute(k, v) { el.attributes[k] = String(v); },
                        addEventListener(type, fn) { (listeners[type] ||= []).push(fn); },
                        dispatch(type) { (listeners[type] || []).forEach(fn => fn()); },
                        closest(sel) {
                          const cls = sel.startsWith('.') ? sel.slice(1) : null;
                          for (let cur = el; cur; cur = cur.parentElement) {
                            if (cls && cur.classes.has(cls)) return cur;
                          }
                          return null;
                        },
                        matches(part) {
                          const s = part.trim();
                          if (s.startsWith('#')) return el.attributes.id === s.slice(1);
                          if (s.startsWith('.')) return el.classes.has(s.slice(1));
                          if (s.startsWith('[') && s.endsWith(']')) {
                            const key = s.slice(1, -1);
                            return key in el.attributes || (key === 'data-test-group' && 'testGroup' in el.dataset);
                          }
                          return el.tagName.toLowerCase() === s.toLowerCase();
                        },
                        querySelectorAll(sel) {
                          const parts = sel.split(',').map(p => p.trim());
                          const out = [];
                          const walk = (node, directOnly) => {
                            for (const child of node.children) {
                              if (parts.some(p => {
                                if (p.startsWith(':scope > ')) {
                                  const chain = p.slice(':scope > '.length).split(' > ').map(x => x.trim());
                                  return chain.length === 1 && directOnly && child.matches(chain[0]);
                                }
                                return !directOnly && child.matches(p);
                              })) {
                                out.push(child);
                              }
                              if (!directOnly) walk(child, false);
                            }
                          };
                          const hasScopeChain = parts.some(p => p.startsWith(':scope > ') && p.split(' > ').length > 2);
                          if (hasScopeChain) {
                            for (const p of parts) {
                              if (p.startsWith(':scope > ')) {
                                const chain = p.slice(':scope > '.length).split(' > ').map(x => x.trim());
                                let level = [el];
                                for (const seg of chain) {
                                  level = level.flatMap(n => n.children.filter(c => c.matches(seg)));
                                }
                                out.push(...level);
                              }
                            }
                            return out;
                          }
                          const scopeOnly = parts.every(p => p.startsWith(':scope > '));
                          walk(el, scopeOnly);
                          return out;
                        },
                        querySelector(sel) { return el.querySelectorAll(sel)[0] || null; }
                      };
                      return el;
                    }

                    const root = makeElement('div', [], {});
                    const controls = root.append(makeElement('div', ['test-filters'], {}));
                    const search = controls.append(makeElement('input', [], { id: 'test-search' }));
                    const failed = controls.append(makeElement('input', [], { id: 'failed-only' }));
                    const allButton = controls.append(makeElement('button', [], { 'data-group-filter': 'all', dataset: { groupFilter: 'all' } }));
                    const groupButton = controls.append(makeElement('button', [], { 'data-group-filter': 'unit', dataset: { groupFilter: 'unit' } }));
                    const aggregate = root.append(makeElement('section', [], { 'data-summary-group': 'all', dataset: { summaryGroup: 'all' } }));
                    const groupSummary = root.append(makeElement('section', [], { 'data-summary-group': 'unit', dataset: { summaryGroup: 'unit' } }));

                    const noMatches = root.append(makeElement('p', [], { id: 'no-test-matches' }, 'No tests match the filters.'));
                    noMatches.hidden = true;
                    const section = root.append(makeElement('section', ['test-group'], { dataset: { testGroup: 'unit' } }));
                    const topPkg = section.append(makeElement('details', ['package'], {}));
                    topPkg.append(makeElement('summary', [], {}, 'ExampleTests 2'));
                    const parentPkg = topPkg.append(makeElement('details', ['package'], {}));
                    parentPkg.append(makeElement('summary', [], {}, 'Parent 2'));
                    const parentList = parentPkg.append(makeElement('ul', [], {}));
                    const failingCase = parentList.append(makeElement('li', ['failed'], {}, 'failingCase() 2 ms'));
                    const childSuite = parentPkg.append(makeElement('details', ['suite'], {}));
                    childSuite.append(makeElement('summary', [], {}, 'Child 1'));
                    const childList = childSuite.append(makeElement('ul', [], {}));
                    const passingCase = childList.append(makeElement('li', ['passed'], {}, 'passingCase() 2 ms'));

                    globalThis.document = {
                      querySelector: sel => root.querySelector(sel),
                      querySelectorAll: sel => root.querySelectorAll(sel)
                    };
                    """#
                context.evaluateScript(harness)
                if allPassing {
                    context.evaluateScript(
                        """
                        failingCase.classes.delete('failed'); failingCase.classes.add('passed');
                        aggregate.append(makeElement('span', ['all-passed'], {}));
                        groupSummary.append(makeElement('span', ['all-passed'], {}));
                        """)
                }
                context.evaluateScript(EmbeddedWebAssets.Scripts.testsFilter)
                if let scriptError {
                    Issue.record("JS setup error: \(scriptError)")
                }
                context.evaluateScript(
                    """
                    search.value = \(String(reflecting: query));
                    failed.checked = \(failedOnly ? "true" : "false");
                    search.dispatch('input');
                    failed.dispatch('change');
                    """
                )
                if let group {
                    context.evaluateScript(
                        group == "unit"
                            ? "groupButton.dispatch('click')"
                            : "groupButton.dispatch('click'); allButton.dispatch('click')")
                }
                if let scriptError {
                    Issue.record("JS execution error: \(scriptError)")
                }
                return FilterState(
                    aggregateHidden: context.evaluateScript("aggregate.hidden").toBool(),
                    groupSummaryHidden: context.evaluateScript("groupSummary.hidden").toBool(),
                    noMatchesHidden: context.evaluateScript("noMatches.hidden").toBool(),
                    noMatchesMessage: context.evaluateScript("noMatches.textContent").toString(),
                    sectionHidden: context.evaluateScript("section.hidden").toBool(),
                    topPackageHidden: context.evaluateScript("topPkg.hidden").toBool(),
                    topPackageOpen: context.evaluateScript("topPkg.open").toBool(),
                    parentPackageHidden: context.evaluateScript("parentPkg.hidden").toBool(),
                    parentPackageOpen: context.evaluateScript("parentPkg.open").toBool(),
                    failingCaseHidden: context.evaluateScript("failingCase.hidden").toBool(),
                    childSuiteHidden: context.evaluateScript("childSuite.hidden").toBool(),
                    passingCaseHidden: context.evaluateScript("passingCase.hidden").toBool()
                )
            }
        #endif

    }
}
