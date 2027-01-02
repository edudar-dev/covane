import Foundation
import Testing

@testable import CovaneCore

extension Site {
    @Suite struct TestsPageTests {
        private func page(_ cases: [TestResults.TestCase], title: String = "Coverage") -> String {
            TestsPage(title: title, results: TestResults(cases: cases)).html
        }

        private func testCase(
            _ suite: String, _ name: String, _ outcome: TestResults.Outcome = .passed,
            seconds: Double? = 0.002, details: TestResults.CaseDetails? = nil
        ) -> TestResults.TestCase {
            TestResults.TestCase(
                suite: suite, name: name, seconds: seconds, outcome: outcome, details: details)
        }

        private var failing: TestResults.TestCase {
            testCase(
                "PathTests", "rejectsEmpty()",
                .failed(message: "Expected <a> & b", details: "Path.swift:12"))
        }

        @Test func theCardsCountEveryOutcome() {
            let html = page([
                testCase("PathTests", "joins()"), failing,
                testCase("FieldTests", "onLinux()", .skipped(message: "")),
            ])

            #expect(html.contains("1 failed · 1 skipped"))
            #expect(html.contains("1<span> / 3</span>"))
        }

        @Test func aSingleTestShowsItsOutcomeInTheCards() {
            let html = page([testCase("PathTests", "joins()")])
            #expect(html.contains("1<span> / 1</span>"))
            #expect(html.contains("0 failed · 0 skipped"))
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

        @Test func emptyResultsGiveTheEscapedReasonTheyAreMissing() {
            let html = TestsPage(
                title: "Kit", results: TestResults(cases: []),
                missingResultsReason: "<Tests> did not run"
            ).html

            #expect(html.contains(#"<p class="reason">&lt;Tests&gt; did not run</p>"#))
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

        @Test func filenameSuitesStayAsSingleSuitesWithoutDotNesting() {
            let html = page([
                testCase("rail-layout.spec.ts", "keeps the rail aligned"),
                testCase("rail-layout.spec.ts", "collapses on narrow widths"),
                testCase("button.test.tsx", "renders label"),
                testCase("app.spec.js", "loads"),
                testCase("foo.v2.spec.mts", "checks v2"),
                testCase("test_parser.py", "parses"),
            ]).withCompactHTMLLayout

            #expect(!html.contains(#"<details class="package""#))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>rail-layout.spec.ts <span class="count">2</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>button.test.tsx <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite" open><summary>app.spec.js <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>foo.v2.spec.mts <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>test_parser.py <span class="count">1</span></summary>"#
                ))
        }

        @Test func pathSuitesWithSlashesOrBackslashesDoNotSplitOnDots() {
            let html = page([
                testCase("smoke/real-report.spec.ts", "renders"),
                testCase(#"e2e\login.spec.ts"#, "signs in"),
                testCase("example.com/pkg/sub", "runs"),
            ]).withCompactHTMLLayout

            #expect(!html.contains(#"<details class="package""#))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>smoke/real-report.spec.ts <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite" open><summary>e2e\login.spec.ts <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>example.com/pkg/sub <span class="count">1</span></summary>"#
                ))
        }

        @Test func doubleColonSeparatorStillNestsFilenameLeafSuite() {
            let html = page([
                testCase("browser::rail-layout.spec.ts", "keeps rail"),
                testCase("browser::shared-header.spec.ts", "shows tabs"),
            ]).withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<details class="package" open><summary>browser <span class="count">2</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite" open><summary>rail-layout.spec.ts <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>shared-header.spec.ts <span class="count">1</span></summary>"#
                ))
        }

        @Test func capitalizedModuleSegmentsMatchingExtensionNamesStillNest() {
            let html = page([
                testCase("MyApp.Go", "starts()"),
                testCase("MyApp.Swift", "builds()"),
                testCase("MyApp.C", "links()"),
            ]).withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<details class="package" open><summary>MyApp <span class="count">3</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite" open><summary>C <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>Go <span class="count">1</span></summary>"#
                ))
            #expect(
                html.contains(
                    #"<details class="suite"><summary>Swift <span class="count">1</span></summary>"#
                ))
        }

        @Test func rendersInlineCaseDetailsWithEscapingAndDropsUnsafeLinks() throws {
            let details = TestResults.CaseDetails(
                title: "Shows <detail> & cue",
                notes: ["Summary <note> & text"],
                entries: [
                    .init(label: "Given", value: "a <report>"),
                    .init(label: "Given", value: "and more"),
                ],
                links: [
                    .init(
                        label: "Scenario",
                        url: "https://github.com/example/repo/blob/abc/s.md?a=1&b=2#L5"),
                    .init(label: "UnsafeJS", url: "javascript:alert(1)"),
                    .init(label: "UnsafeHTTP", url: "http://example.com"),
                    .init(label: "Relative", url: "../local/file.md"),
                ])
            let html = page([testCase("Suite", "renders()", details: details)])

            #expect(html.contains(#"<details class="case-details">"#))
            #expect(html.contains("<summary>Shows &lt;detail&gt; &amp; cue</summary>"))
            #expect(html.contains(#"<p class="case-note">Summary &lt;note&gt; &amp; text</p>"#))
            #expect(html.contains("<dt>Given</dt><dd>a &lt;report&gt;</dd>"))
            #expect(html.contains("<dt>Given</dt><dd>and more</dd>"))
            #expect(
                html.contains(
                    #"<a href="https://github.com/example/repo/blob/abc/s.md?a=1&amp;b=2#L5">Scenario</a>"#
                ))
            #expect(!html.contains("UnsafeJS"))
            #expect(!html.contains("UnsafeHTTP"))
            #expect(!html.contains("Relative"))
            #expect(!html.contains("javascript:"))
        }

        @Test func caseDetailsCueFallsBackFromDetailToLinkToNotes() {
            let detailOnly = TestResults.CaseDetails(
                entries: [.init(label: "Given", value: "something")])
            let linkOnly = TestResults.CaseDetails(
                links: [.init(label: "Spec", url: "https://example.com/spec")])
            let noteOnly = TestResults.CaseDetails(notes: ["Just a note"])

            let html = page([
                testCase("Suite", "a()", details: detailOnly),
                testCase("Suite", "b()", details: linkOnly),
                testCase("Suite", "c()", details: noteOnly),
            ])

            #expect(html.contains("<summary>Given</summary>"))
            #expect(html.contains("<summary>Spec</summary>"))
            #expect(html.contains("<summary>Notes</summary>"))
        }

        @Test func plainCaseAndUnsafeOnlyLinksEmitNoDetailsMarkup() {
            let unsafeOnly = TestResults.CaseDetails(
                links: [.init(label: "UnsafeLocalLink", url: "file:///tmp/checkout/file.swift")])
            let html = page([
                testCase("Suite", "plain()"),
                testCase("Suite", "unsafe()", details: unsafeOnly),
            ])

            #expect(!html.contains(#"class="case-details""#))
            #expect(!html.contains("UnsafeLocalLink"))
        }

        @Test func titleOnlyCaseRendersNonInteractiveSublineWithoutDisclosure() {
            let titleOnly = TestResults.CaseDetails(title: "Plain <title> cue")
            let titleAndUnsafeLink = TestResults.CaseDetails(
                title: "Only unsafe link",
                links: [.init(label: "UnsafeLocalLink", url: "file:///tmp/checkout/file.swift")])
            let html = page([
                testCase("Suite", "titleOnly()", details: titleOnly),
                testCase("Suite", "unsafeLink()", details: titleAndUnsafeLink),
            ])

            #expect(!html.contains(#"class="case-details""#))
            #expect(html.contains(#"<p class="case-title">Plain &lt;title&gt; cue</p>"#))
            #expect(html.contains(#"<p class="case-title">Only unsafe link</p>"#))
            #expect(!html.contains("UnsafeLocalLink"))
        }
    }
}
