import Foundation
import Testing

@testable import CovaneCore

#if canImport(JavaScriptCore)
    import JavaScriptCore
#endif

extension Site {
    @Suite struct IndexPageTests {
        @Test func incompleteCoverageShowsBannerWithFailedCountAndTestsLinkAndOmitsDeltas() {
            let results = TestResults(cases: [
                TestResults.TestCase(
                    suite: "KitTests", name: "a()", seconds: nil,
                    outcome: .failed(message: "bad", details: "")),
                TestResults.TestCase(
                    suite: "KitTests", name: "b()", seconds: nil,
                    outcome: .failed(message: "bad", details: "")),
            ])
            let baseline = RunTotals(
                commit: "old1234", date: Date(timeIntervalSince1970: 0), tests: nil,
                files: sampleFiles)
            let html = IndexPage(
                title: "Coverage", files: sampleFiles, tests: .results(results), commit: "abc1234",
                baseline: baseline, incompleteCoverage: true
            ).html.withCompactHTMLLayout

            #expect(html.contains(#"<p class="incomplete-notice" role="status">"#))
            #expect(html.contains("Tests failed: coverage may be incomplete."))
            #expect(html.contains("2 tests failed. No comparison with earlier runs."))
            #expect(html.contains(#"<a href="tests.html">View test results</a>"#))
            #expect(!html.contains("has-baseline"))
            #expect(!html.contains(#"data-sort="change""#))
            #expect(!html.contains("new since baseline"))
        }

        @Test func incompleteCoverageWithoutTestsOmitsLinkAndFailedCount() {
            let html = IndexPage(
                title: "Coverage", files: sampleFiles, tests: nil, commit: "abc1234",
                incompleteCoverage: true
            ).html.withCompactHTMLLayout

            #expect(html.contains("Tests failed: coverage may be incomplete."))
            #expect(html.contains("No comparison with earlier runs."))
            #expect(!html.contains("View test results"))
            #expect(!html.contains("tests failed."))
        }

        @Test func coverageCardsShowLineTotalsAndTheHeaderShowsTheCommit() {
            let html = IndexPage(
                title: "Coverage", files: sampleFiles,
                tests: .counts(TestCounts(total: 905, failed: 2, skipped: 1)), commit: "abc1234"
            ).html.withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<p class="value">76.4<span class="percent-unit">%</span></p><p class="detail">107 of 140 lines"#
                ))
            #expect(!html.contains("905 tests"))
            #expect(!html.contains("tests.html"))
            #expect(html.contains(#"<span class="revision">abc1234</span>"#))
        }

        @Test func testResultsAddTheTestsTab() {
            let results = TestResults(cases: [
                TestResults.TestCase(suite: "KitTests", name: "a()", seconds: nil, outcome: .passed)
            ])
            let html = IndexPage(
                title: "Coverage", files: sampleFiles, tests: .results(results), commit: nil
            )
            .html.withCompactHTMLLayout

            #expect(html.withPlainTabs.contains(#"<a href="tests.html">Tests</a>"#))
        }

        @Test func withoutTestCountsTheHeadlineLeavesTestsOut() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            #expect(!html.contains("tests.html"))
            #expect(!html.contains("commit"))
        }

        @Test func eachModuleRowShowsItsBarPercentageAndCounts() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<summary class="row"><span class="name">App</span>"#
                        + #"<span class="bar"><span class="fill low" style="width: 70.0%"></span></span>"#
                        + #"<span class="percent low">70.0%</span><span class="missed">30</span>"#
                        + "</summary>"))
        }

        @Test func eachFileRowLinksToItsSourcePage() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<a class="row file" href="coverage/App/UI/View.swift.html""#
                        + #" data-name="View.swift" data-percent="70.00" data-missed="30" data-lines="100" style="--depth: 2">"#
                        + #"<span class="name">View.swift</span>"#))
        }

        @Test func theIndexLinksTheSharedStylesheetFromTheRoot() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            #expect(html.contains(#"<link rel="stylesheet" href="report.css">"#))
        }

        @Test func namesAreEscaped() {
            let html = IndexPage(
                title: "Coverage",
                files: [
                    FileTotals(
                        relativePath: "A&B/C<D>.swift", lines: LineSummary(count: 1, covered: 1))
                ],
                tests: nil, commit: "<sha>"
            ).html.withCompactHTMLLayout

            #expect(html.contains(#"<span class="name">A&amp;B</span>"#))
            #expect(html.contains(#"<span class="name">C&lt;D&gt;.swift</span>"#))
            #expect(html.contains(#"<span class="revision">&lt;sha&gt;</span>"#))
        }

        @Test func theJobSummaryListsTestsTotalsAndModules() {
            let markdown = JobSummary(
                files: sampleFiles, tests: TestCounts(total: 905, failed: 2, skipped: 1),
                commit: "abc1234"
            ).markdown

            #expect(
                markdown == """
                    ### Coverage at abc1234

                    **905 tests**: 902 passed, 2 failed, 1 skipped.

                    Line coverage: **76.4%** (107 of 140 lines).

                    | Module | Line coverage | Missed | Lines |
                    | --- | ---: | ---: | ---: |
                    | App | 70.0% | 30 | 100 |
                    | Core | 92.5% | 3 | 40 |

                    """)
        }

        @Test func theJobSummaryLeavesOutWhatItWasNotGiven() {
            let markdown = JobSummary(files: sampleFiles, tests: nil, commit: nil).markdown

            #expect(markdown.hasPrefix("### Coverage\n\nLine coverage: "))
        }

        @Test func columnHeadersSortWorstFirstForNumbers() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            #expect(
                html.contains(#"<button type="button" data-sort="name" data-first="ascending">"#))
            #expect(
                html.contains(#"<button type="button" data-sort="percent" data-first="ascending">"#)
            )
            #expect(
                html.contains(#"<button type="button" data-sort="missed" data-first="descending">"#)
            )
            #expect(!html.contains(#"data-sort="lines""#))
        }

        @Test func controlsThatNeedTheScriptStartHidden() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            #expect(html.contains(#"<div class="toolbar" data-needs-script hidden>"#))
            #expect(html.contains(#"<div class="row columns" data-needs-script hidden>"#))
            #expect(html.contains(#"<input id="filter" type="search""#))
        }

        @Test func fileFilterStatusStartsEmptyForScriptFreeReports() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            #expect(html.contains(#"<p id="file-filter-status" role="status"></p>"#))
        }

        @Test func theLegendStatesTheThresholds() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            #expect(html.contains("90% and up"))
            #expect(html.contains("75% and up"))
            #expect(html.contains("below 75%"))
        }

        @Test func modulesSitInOneListTheScriptCanReorder() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            let list = html.range(of: #"<div class="modules">"#)
            let firstModule = html.range(of: #"<details class="module""#)
            #expect(list != nil)
            #expect(
                (list?.upperBound ?? html.endIndex) <= (firstModule?.lowerBound ?? html.startIndex))
        }

        @Test func theTitleNamesTheTabAndTheSite() {
            let html = IndexPage(
                title: "Kit & Tools coverage", files: sampleFiles, tests: nil, commit: nil
            )
            .html.withCompactHTMLLayout

            #expect(html.contains("<title>Coverage · Kit &amp; Tools coverage</title>"))
            #expect(html.contains("Kit &amp; Tools coverage</h1>"))
        }

        @Test func theTitleIncludesShortCommitAndMessageWhenSupplied() {
            let html = IndexPage(
                title: "Kit", files: sampleFiles, tests: nil,
                commit: "abcdef1234567890", subject: "Fix sorting & filtering"
            )
            .html.withCompactHTMLLayout

            #expect(
                html.contains(
                    "<title>Coverage · abcdef1 · Fix sorting &amp; filtering · Kit</title>"))
        }

        @Test func theTitleTruncatesLongCommitMessagesReasonably() {
            let longSubject =
                "Refactor coverage aggregation pipeline to handle nested targets cleanly"
            let html = IndexPage(
                title: "Kit", files: sampleFiles, tests: nil,
                commit: "abcdef1234567890", subject: longSubject
            )
            .html.withCompactHTMLLayout

            #expect(
                html.contains(
                    "<title>Coverage · abcdef1 · Refactor coverage aggregation pipeline to handle… · Kit</title>"
                ))
        }

        @Test func theTitleKeepsCommitMessagesAtTheLengthLimit() {
            let exactLimitSubject = String(repeating: "a", count: SiteHeader.maxTitleSubjectLength)
            let html = IndexPage(
                title: "Kit", files: sampleFiles, tests: nil,
                commit: "abcdef1", subject: exactLimitSubject
            )
            .html.withCompactHTMLLayout

            #expect(
                html.contains(
                    "<title>Coverage · abcdef1 · \(exactLimitSubject) · Kit</title>"))
        }

        @Test func theHeaderShowsTheCoverageTabSelected() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            #expect(
                html.withPlainTabs.contains(
                    #"<a href="index.html" aria-current="page">Coverage</a>"#))
        }

        @Test func theTestsTabAppearsOnlyWithATestsPage() {
            let results = TestResults(cases: [])
            let withPage = IndexPage(
                title: "Coverage", files: sampleFiles, tests: .results(results), commit: nil
            ).html.withCompactHTMLLayout
            let withCountsOnly = IndexPage(
                title: "Coverage", files: sampleFiles,
                tests: .counts(TestCounts(total: 1, failed: 0, skipped: 0)), commit: nil
            ).html.withCompactHTMLLayout

            #expect(withPage.withPlainTabs.contains(#"<a href="tests.html">Tests</a>"#))
            #expect(!withCountsOnly.withPlainTabs.contains(">Tests</a>"))
        }

        @Test func aSingleTestIsNotPluralInTheJobSummary() {
            let markdown = JobSummary(
                files: sampleFiles, tests: TestCounts(total: 1, failed: 0, skipped: 0), commit: nil
            ).markdown

            #expect(markdown.contains("**1 test**: 1 passed"))
        }

        private let baselineRun = RunTotals(
            commit: nil, date: Date(timeIntervalSince1970: 0), tests: nil,
            files: [
                FileTotals(
                    relativePath: "App/UI/View.swift", lines: LineSummary(count: 100, covered: 60))
            ])

        @Test func withABaselineEachRowShowsItsChangeAfterMissedLines() {
            let html = IndexPage(
                title: "Coverage", files: sampleFiles, tests: nil, commit: nil,
                baseline: baselineRun
            ).html.withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<span class="percent low">70.0%</span>"#
                        + #"<span class="missed">30</span><span class="change up">+10.0</span>"#))
        }

        @Test func withABaselineFilesMissingFromItShowNew() {
            let html = IndexPage(
                title: "Coverage", files: sampleFiles, tests: nil, commit: nil,
                baseline: baselineRun
            ).html.withCompactHTMLLayout

            #expect(html.contains(#"<span class="change new">new</span>"#))
        }

        @Test func withABaselineTheColumnHeaderNamesTheChange() {
            let html = IndexPage(
                title: "Coverage", files: sampleFiles, tests: nil, commit: nil,
                baseline: baselineRun
            ).html.withCompactHTMLLayout

            #expect(html.contains(#"data-sort="change" data-first="ascending">Change</button>"#))
            #expect(html.contains(#"<body class="index-page has-baseline">"#))
        }

        @Test func withoutABaselineThereIsNoChangeColumn() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            // The page script names the change columns whether or not there are any.
            let markup = html.replacingOccurrences(
                of: "(?s)<script>.*?</script>", with: "", options: .regularExpression)
            #expect(!markup.contains("change"))
            #expect(!markup.contains("has-baseline"))
        }

        @Test func withABaselineTheCoverageCardShowsTheTotalChange() {
            let html = IndexPage(
                title: "Coverage", files: sampleFiles, tests: nil, commit: nil,
                baseline: baselineRun
            ).html.withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<p class="value">76.4<span class="percent-unit">%</span></p><p class="detail">"#
                        + #"<span class="change up">+16.4 pp</span> since baseline</p>"#
                        + #"<p class="detail">107 of 140 lines"#))
        }

        @Test func withoutABaselineTheCoverageCardHasNoChange() {
            let html = IndexPage(title: "Coverage", files: sampleFiles, tests: nil, commit: nil)
                .html.withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<p class="value">76.4<span class="percent-unit">%</span></p><p class="detail">107 of 140 lines"#
                ))
        }

        @Test func withABaselineTheJobSummaryShowsTheTotalChange() {
            let markdown = JobSummary(
                files: sampleFiles, tests: nil, commit: nil, baseline: baselineRun
            ).markdown

            #expect(
                markdown.contains(
                    "Line coverage: **76.4%** (107 of 140 lines), +16.4 since the baseline."))
        }

        @Test func withABaselineTheJobSummaryTableGetsAChangeColumn() {
            let markdown = JobSummary(
                files: sampleFiles, tests: nil, commit: nil, baseline: baselineRun
            ).markdown

            #expect(markdown.contains("| Module | Line coverage | Change | Missed | Lines |"))
            #expect(markdown.contains("| --- | ---: | ---: | ---: | ---: |"))
            #expect(markdown.contains("| App | 70.0% | +10.0 | 30 | 100 |"))
            #expect(markdown.contains("| Core | 92.5% | new | 3 | 40 |"))
        }

        @Test func coverageCardsShowTotalsWithoutTestCounts() {
            let html = IndexPage(
                title: "Coverage", files: sampleFiles,
                tests: .counts(TestCounts(total: 905, failed: 2, skipped: 1)), commit: nil
            ).html.withCompactHTMLLayout
            #expect(html.contains("Line coverage</h2>"))
            #expect(html.contains("107 of 140 lines"))
            #expect(html.contains("Missed lines</h2><p class=\"value\">33</p>"))
            #expect(html.contains("Files</h2><p class=\"value\">4</p>"))
            #expect(!html.contains("905 tests"))
        }

        @Test func coverageCardsShowMissedAndNewFileChangesAgainstTheBaseline() {
            let html = IndexPage(
                title: "Coverage", files: sampleFiles, tests: nil, commit: nil,
                baseline: baselineRun
            ).html.withCompactHTMLLayout
            #expect(html.contains("-7 since baseline"))
            #expect(html.contains("3 new since baseline"))
        }

        @Test func branchAndConditionCardsShowTheirTotalsAndChanges() {
            let file = FileTotals(
                relativePath: "Kit/a.c", lines: LineSummary(count: 10, covered: 8),
                branches: CoverageCount(total: 8, covered: 5),
                conditions: CoverageCount(total: 4, covered: 1))
            let before = RunTotals(
                commit: nil, date: Date(timeIntervalSince1970: 0), tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Kit/a.c", lines: file.lines,
                        branches: CoverageCount(total: 4, covered: 2),
                        conditions: CoverageCount(total: 4, covered: 2))
                ])
            let html = IndexPage(
                title: "Coverage", files: [file], tests: nil, commit: nil, baseline: before
            ).html.withCompactHTMLLayout
            #expect(html.contains("Branch coverage</h2>"))
            #expect(html.contains("5 of 8 outcomes"))
            #expect(html.contains("+12.5 pp</span> since baseline"))
            #expect(html.contains("Condition coverage</h2>"))
            #expect(html.contains("1 of 4 conditions"))
            #expect(html.contains("-25.0 pp</span> since baseline"))
        }

        @Test func topLevelFileWithoutFolderKeepsItsNameInFileRow() {
            let html = IndexPage(
                title: "Coverage",
                files: [
                    FileTotals(relativePath: "main.rs", lines: LineSummary(count: 10, covered: 8))
                ],
                tests: nil, commit: nil
            ).html.withCompactHTMLLayout
            #expect(
                html.contains(
                    #"<a class="row file" href="coverage/main.rs.html" data-name="main.rs""#))
            #expect(!html.contains(#"<span class="name"></span>"#))
        }

        @Test func topLevelFileRendersAsPlainRowWithoutModuleWrapper() {
            let html = IndexPage(
                title: "Coverage",
                files: [
                    FileTotals(
                        relativePath: "metadata.rs", lines: LineSummary(count: 10, covered: 8))
                ],
                tests: nil, commit: nil
            ).html.withCompactHTMLLayout
            let modulesSection = html.components(separatedBy: #"<div class="modules">"#)[1]
            #expect(
                modulesSection.contains(
                    #"<a class="row file" href="coverage/metadata.rs.html" data-name="metadata.rs""#
                ))
            #expect(!modulesSection.contains(#"<details class="module""#))
            let nameTag = #"<span class="name">metadata.rs</span>"#
            #expect(modulesSection.components(separatedBy: nameTag).count == 2)
        }

        @Test func mixedTopLevelFilesAndFolderModulesRenderAppropriately() {
            let html = IndexPage(
                title: "Coverage",
                files: [
                    FileTotals(
                        relativePath: "metadata.rs", lines: LineSummary(count: 10, covered: 8)),
                    FileTotals(
                        relativePath: "pricing/command.rs",
                        lines: LineSummary(count: 20, covered: 15)),
                ],
                tests: nil, commit: nil
            ).html.withCompactHTMLLayout
            let modulesSection = html.components(separatedBy: #"<div class="modules">"#)[1]
            #expect(
                modulesSection.contains(
                    #"<a class="row file" href="coverage/metadata.rs.html" data-name="metadata.rs""#
                ))
            #expect(
                modulesSection.contains(
                    #"<details class="module" data-name="pricing""#))
            #expect(!modulesSection.contains(#"<details class="module" data-name="metadata.rs""#))
        }

        @Test func initialFileTableOrdersFoldersBeforeFilesAtEachLevel() {
            let paths = [
                "Z.swift", "Z/Z.swift", "Z/A.swift", "A.swift", "A/Z.swift", "A/A.swift",
                "A/Z/Leaf.swift", "A/B/Leaf.swift",
            ]
            let files = paths.map {
                FileTotals(relativePath: $0, lines: LineSummary(count: 1, covered: 1))
            }
            let html = IndexPage(title: "Coverage", files: files, tests: nil, commit: nil).html
                .withCompactHTMLLayout
            let names = html.matches(of: /data-name="([^"]+)"/).map { String($0.1) }

            #expect(
                names == [
                    "A", "B", "Leaf.swift", "Z", "Leaf.swift", "A.swift", "Z.swift",
                    "Z", "A.swift", "Z.swift", "A.swift", "Z.swift",
                ])
        }

        @Test func nestedDirectoriesRenderAsExpandableSubmodulesInsteadOfFlattenedPaths() {
            let files = [
                FileTotals(
                    relativePath: "CovaneCore/Coverage/BaselineComparison.swift",
                    lines: LineSummary(count: 20, covered: 18)),
                FileTotals(
                    relativePath: "CovaneCore/Coverage/LineCoverage.swift",
                    lines: LineSummary(count: 10, covered: 10)),
                FileTotals(
                    relativePath: "CovaneCore/Options/CommandHelp.swift",
                    lines: LineSummary(count: 10, covered: 5)),
                FileTotals(
                    relativePath: "CovaneCore/Root.swift",
                    lines: LineSummary(count: 10, covered: 9)),
            ]
            let html = IndexPage(title: "Coverage", files: files, tests: nil, commit: nil).html
                .withCompactHTMLLayout
            let modulesSection = html.components(separatedBy: #"<div class="modules">"#)[1]

            #expect(modulesSection.contains(#"<details class="module" data-name="CovaneCore""#))
            #expect(
                modulesSection.contains(
                    #"<details class="module" data-name="Coverage" data-percent="93.33""#))
            #expect(
                modulesSection.contains(
                    #"<details class="module" data-name="Options" data-percent="50.00""#))
            #expect(!modulesSection.contains("Coverage/BaselineComparison.swift</span"))
            #expect(!modulesSection.contains("Options/CommandHelp.swift</span"))
            #expect(
                modulesSection.contains(
                    #"<a class="row file" href="coverage/CovaneCore/Coverage/BaselineComparison.swift.html""#
                        + #" data-name="BaselineComparison.swift""#))
            #expect(
                modulesSection.contains(
                    #"<a class="row file" href="coverage/CovaneCore/Root.swift.html""#
                        + #" data-name="Root.swift""#))
        }

        @Test func nestedDirectoryRowsRollUpLineRegionBranchAndConditionTotals() {
            let files = [
                FileTotals(
                    relativePath: "Kit/Sub/A.swift",
                    lines: LineSummary(count: 10, covered: 8),
                    regions: CoverageCount(total: 4, covered: 2),
                    branches: CoverageCount(total: 6, covered: 3),
                    conditions: CoverageCount(total: 4, covered: 2)),
                FileTotals(
                    relativePath: "Kit/Sub/B.swift",
                    lines: LineSummary(count: 10, covered: 10),
                    regions: CoverageCount(total: 4, covered: 4),
                    branches: CoverageCount(total: 2, covered: 1),
                    conditions: CoverageCount(total: 4, covered: 4)),
            ]
            let html = IndexPage(title: "Coverage", files: files, tests: nil, commit: nil).html
                .withCompactHTMLLayout
            let subSection = html.components(
                separatedBy: #"<details class="module" data-name="Sub""#)[1]

            #expect(subSection.contains(#"data-percent="90.00" data-missed="2" data-lines="20""#))
            #expect(subSection.contains(#"data-region-percent="75.00" data-region-missed="2""#))
            #expect(
                subSection.contains(
                    #"<summary class="row"><span class="name">Sub</span>"#))
            #expect(
                subSection.contains(
                    #"<span class="percent high">90.0%</span><span class="missed">2</span>"#))
            #expect(subSection.contains(#"50.0%</span> 4/8"#))
            #expect(subSection.contains(#"75.0%</span> 6/8"#))
        }

        @Test func nestedDirectoryRowsShowBaselineChangesAndNewForAbsentSubdirectories() {
            let before = RunTotals(
                commit: nil, date: Date(timeIntervalSince1970: 0), tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Kit/Existing/A.swift",
                        lines: LineSummary(count: 10, covered: 5),
                        regions: CoverageCount(total: 4, covered: 2))
                ])
            let current = [
                FileTotals(
                    relativePath: "Kit/Existing/A.swift",
                    lines: LineSummary(count: 10, covered: 7),
                    regions: CoverageCount(total: 4, covered: 3)),
                FileTotals(
                    relativePath: "Kit/Existing/B.swift",
                    lines: LineSummary(count: 10, covered: 10),
                    regions: CoverageCount(total: 4, covered: 4)),
                FileTotals(
                    relativePath: "Kit/BrandNew/C.swift",
                    lines: LineSummary(count: 10, covered: 8),
                    regions: CoverageCount(total: 4, covered: 4)),
            ]
            let html = IndexPage(
                title: "Coverage", files: current, tests: nil, commit: nil, baseline: before
            ).html.withCompactHTMLLayout

            let existingStart =
                html.components(separatedBy: #"<details class="module" data-name="Existing""#)[1]
            let existingSummary = existingStart.components(separatedBy: "</summary>")[0]
            #expect(existingSummary.contains(#"<span class="change up">+35.0</span>"#))
            #expect(
                existingSummary.contains(
                    #"<span class="regions-change"><span class="change up">+37.5</span></span>"#))

            let brandNewStart =
                html.components(separatedBy: #"<details class="module" data-name="BrandNew""#)[1]
            let brandNewSummary = brandNewStart.components(separatedBy: "</summary>")[0]
            #expect(brandNewSummary.contains(#"<span class="change new">new</span>"#))
            #expect(
                brandNewSummary.contains(
                    #"<span class="regions-change"><span class="change new">new</span></span>"#))
        }

        @Test func firstModuleStartsOpenAndFolderPathsAreDistinct() {
            let lines = LineSummary(count: 10, covered: 9)
            let files = [
                FileTotals(relativePath: "Z/Nested/Z.swift", lines: lines),
                FileTotals(relativePath: "A/Nested/A.swift", lines: lines),
                FileTotals(relativePath: "Root.swift", lines: lines),
            ]
            let html = IndexPage(title: "Coverage", files: files, tests: nil, commit: nil).html
                .withCompactHTMLLayout
            #expect(html.contains(#"data-folder-path="A" open>"#))
            #expect(html.contains(#"data-folder-path="Z">"#))
            #expect(html.contains(#"data-folder-path="A/Nested">"#))
            #expect(html.contains(#"data-folder-path="Z/Nested">"#))
        }

        @Test func firstModuleOpensInCaseInsensitiveNameOrder() {
            let lines = LineSummary(count: 10, covered: 9)
            let files = [
                FileTotals(relativePath: "Zebra/Z.swift", lines: lines),
                FileTotals(relativePath: "apple/A.swift", lines: lines),
            ]
            let html = IndexPage(title: "Coverage", files: files, tests: nil, commit: nil).html
            #expect(html.contains(#"data-folder-path="apple" open>"#))
            #expect(html.contains(#"data-folder-path="Zebra">"#))
        }

        @Test func deeplyNestedDirectoriesExpandMultipleLevels() {
            let files = [
                FileTotals(relativePath: "A/B/C/D.swift", lines: LineSummary(count: 10, covered: 9))
            ]
            let html = IndexPage(title: "Coverage", files: files, tests: nil, commit: nil).html
                .withCompactHTMLLayout
            let modulesSection = html.components(separatedBy: #"<div class="modules">"#)[1]

            #expect(modulesSection.contains(#"<details class="module" data-name="A""#))
            #expect(modulesSection.contains(#"<details class="module" data-name="B""#))
            #expect(modulesSection.contains(#"<details class="module" data-name="C""#))
            #expect(
                modulesSection.contains(
                    #"<a class="row file" href="coverage/A/B/C/D.swift.html" data-name="D.swift""#))
            #expect(modulesSection.contains(#"--depth: 1"#))
            #expect(modulesSection.contains(#"--depth: 2"#))
            #expect(modulesSection.contains(#"--depth: 3"#))
        }

        @Test func baselineNoticeRendersEscapedBannerAboveTheMetricsAndInJobSummary() {
            let notice = "Baseline unavailable: <timeout & retry>"
            let html = IndexPage(
                title: "Coverage", files: sampleFiles, tests: nil, commit: nil,
                baselineNotice: notice
            ).html.withCompactHTMLLayout

            let expectedBanner =
                #"<p class="baseline-notice" role="status">Baseline unavailable: &lt;timeout &amp; retry&gt;</p>"#
            let bannerRange = html.range(of: expectedBanner)
            let cardsRange = html.range(of: #"<section class="metrics""#)
            #expect(bannerRange != nil)
            #expect(cardsRange != nil)
            if let bannerRange, let cardsRange {
                #expect(bannerRange.lowerBound < cardsRange.lowerBound)
            }

            let withoutNotice = IndexPage(
                title: "Coverage", files: sampleFiles, tests: nil, commit: nil
            ).html
            #expect(!withoutNotice.contains("baseline-notice"))

            let markdown = JobSummary(
                files: sampleFiles, tests: nil, commit: "abc1234", baselineNotice: notice
            ).markdown
            #expect(markdown.contains("Note: Baseline unavailable: <timeout & retry>\n"))
        }

        #if canImport(JavaScriptCore)
            @Test(arguments: [true, false])
            func indexSortFilterKeepsFoldersFirstInEitherNameDirection(ascending: Bool) throws {
                let context = try makeIndexSortFilterContext(
                    addingRows: #"""
                        list.append(makeElement('details', ['module'], { name: 'Z' }, {}));
                        for (const container of [list, moduleA]) {
                          for (const name of ['A.swift', 'Z.swift']) {
                            container.append(makeElement('a', ['row', 'file'], { name }, {}));
                          }
                        }
                        for (const name of ['B', 'Y']) {
                          moduleB.append(makeElement('details', ['module'], { name }, {}));
                        }
                        """#)
                if !ascending { context.evaluateScript("nameButton.dispatch('click');") }

                let rootNames =
                    context.evaluateScript("list.children.map(c => c.dataset.name)")
                    .toArray() as? [String]
                let aNames =
                    context.evaluateScript(
                        "moduleA.children.filter(c => !c.matches('summary')).map(c => c.dataset.name)"
                    ).toArray() as? [String]
                let bNames =
                    context.evaluateScript(
                        "moduleB.children.filter(c => !c.matches('summary')).map(c => c.dataset.name)"
                    ).toArray() as? [String]

                #expect(
                    rootNames
                        == (ascending
                            ? ["A", "Z", "A.swift", "Z.swift"] : ["Z", "A", "Z.swift", "A.swift"]))
                #expect(
                    aNames
                        == (ascending
                            ? ["B", "C", "A.swift", "Z.swift"] : ["C", "B", "Z.swift", "A.swift"]))
                #expect(
                    bNames
                        == (ascending
                            ? ["B", "Y", "A.swift", "Z.swift"] : ["Y", "B", "Z.swift", "A.swift"]))
            }

            @Test(arguments: [true, false])
            func indexSortFilterMixesFoldersAndFilesWhenSortingCoverage(ascending: Bool) throws {
                let context = try makeIndexSortFilterContext(
                    addingRows: #"""
                        moduleA.append(makeElement('a', ['row', 'file'], { name: 'Low.swift', percent: '0' }, {}));
                        moduleA.append(makeElement('a', ['row', 'file'], { name: 'High.swift', percent: '100' }, {}));
                        """#)
                context.evaluateScript("percentButton.dispatch('click');")
                if !ascending { context.evaluateScript("percentButton.dispatch('click');") }

                let names =
                    context.evaluateScript(
                        "moduleA.children.filter(c => !c.matches('summary')).map(c => c.dataset.name)"
                    ).toArray() as? [String]
                #expect(
                    names
                        == (ascending
                            ? ["Low.swift", "C", "B", "High.swift"]
                            : ["High.swift", "B", "C", "Low.swift"]))
            }

            @Test func indexSortFilterSortsNestedSiblingsAtEachLevel() throws {
                let context = try makeIndexSortFilterContext()
                context.evaluateScript("percentButton.dispatch('click');")

                let bOrder =
                    context.evaluateScript(
                        "moduleB.children.filter(c => !c.matches('summary')).map(c => c.dataset.name)"
                    ).toArray() as? [String]
                #expect(bOrder == ["Z.swift", "A.swift"])

                let aOrder =
                    context.evaluateScript(
                        "moduleA.children.filter(c => !c.matches('summary')).map(c => c.dataset.name)"
                    ).toArray() as? [String]
                #expect(aOrder == ["C", "B"])
            }

            @Test func indexSortFilterFiltersFullPathsExpandsAncestorsAndClears() throws {
                let context = try makeIndexSortFilterContext()
                context.evaluateScript(
                    """
                    filterInput.value = 'b/a.swift';
                    filterInput.dispatch('input');
                    """
                )

                #expect(context.evaluateScript("moduleA.hidden").toBool() == false)
                #expect(context.evaluateScript("moduleA.open").toBool() == true)
                #expect(context.evaluateScript("moduleB.hidden").toBool() == false)
                #expect(context.evaluateScript("moduleB.open").toBool() == true)
                #expect(context.evaluateScript("fileA.hidden").toBool() == false)
                #expect(context.evaluateScript("fileZ.hidden").toBool() == true)
                #expect(context.evaluateScript("moduleC.hidden").toBool() == true)

                context.evaluateScript(
                    """
                    filterInput.value = '';
                    filterInput.dispatch('input');
                    """
                )

                #expect(context.evaluateScript("moduleA.hidden").toBool() == false)
                #expect(context.evaluateScript("moduleA.open").toBool() == false)
                #expect(context.evaluateScript("moduleB.hidden").toBool() == false)
                #expect(context.evaluateScript("moduleB.open").toBool() == false)
                #expect(context.evaluateScript("fileZ.hidden").toBool() == false)
                #expect(context.evaluateScript("moduleC.hidden").toBool() == false)
            }

            @Test func indexSortFilterRestoresManualDisclosuresAcrossSearchAndNavigation() throws {
                let context = try makeIndexSortFilterContext()
                context.evaluateScript(
                    """
                    moduleA.open = true;
                    moduleB.open = true;
                    moduleB.dispatch('toggle');
                    filterInput.value = 'C/D.swift';
                    filterInput.dispatch('input');
                    moduleC.dispatch('toggle');
                    filterInput.value = '';
                    filterInput.dispatch('input');
                    """)
                #expect(
                    context.evaluateScript("moduleA.open && moduleB.open && !moduleC.open").toBool()
                )
                #expect(
                    context.evaluateScript("JSON.parse(Object.values(storage)[0]).sort()").toArray()
                        as? [String] == ["A", "A/B"])
                // Reinitialize the page script with the same report's stored state.
                context.evaluateScript("moduleA.open = moduleB.open = false")
                context.evaluateScript(EmbeddedWebAssets.Scripts.indexSortFilter)
                #expect(
                    context.evaluateScript("moduleA.open && moduleB.open && !moduleC.open").toBool()
                )
            }

            @Test func indexSortFilterKeepsDisclosuresSeparatePerReport() throws {
                let context = try makeIndexSortFilterContext()
                context.evaluateScript("moduleB.open = true; moduleB.dispatch('toggle')")
                context.evaluateScript(
                    """
                    location.pathname = '/reports/two/index.html';
                    moduleB.open = false;
                    """)
                context.evaluateScript(EmbeddedWebAssets.Scripts.indexSortFilter)
                #expect(!context.evaluateScript("moduleB.open").toBool())
            }

            @Test func indexSortFilterRestoresDisclosuresWithoutStorage() throws {
                let context = try makeIndexSortFilterContext(
                    addingRows: """
                        localStorage.getItem = () => { throw new Error('denied') };
                        localStorage.setItem = () => { throw new Error('denied') };
                        moduleA.open = true;
                        """)
                context.evaluateScript(
                    """
                    filterInput.value = 'A.swift';
                    filterInput.dispatch('input');
                    filterInput.value = '';
                    filterInput.dispatch('input');
                    """)
                #expect(context.evaluateScript("moduleA.open && !moduleB.open").toBool())
            }

            @Test func indexSortFilterReportsOnlyUnmatchedQueries() throws {
                let context = try makeIndexSortFilterContext()
                #expect(context.evaluateScript("status.textContent").toString() == "")

                context.evaluateScript(
                    "filterInput.value = 'missing'; filterInput.dispatch('input')")
                #expect(
                    context.evaluateScript("status.textContent").toString() == "No matching files")
                #expect(context.evaluateScript("moduleA.hidden").toBool())

                context.evaluateScript(
                    "filterInput.value = 'B/A.swift'; filterInput.dispatch('input')")
                #expect(context.evaluateScript("status.textContent").toString() == "")
                #expect(!context.evaluateScript("fileA.hidden").toBool())

                context.evaluateScript(
                    "filterInput.value = 'missing'; filterInput.dispatch('input')")
                context.evaluateScript("filterInput.value = '  '; filterInput.dispatch('input')")
                #expect(context.evaluateScript("status.textContent").toString() == "")
                #expect(!context.evaluateScript("moduleA.hidden").toBool())
            }

            @Test(arguments: ["overall", "missed", "change", "regionMissed", "regionChange"])
            func indexSortFilterFallsBackWhenActiveColumnDisappears(key: String) throws {
                let context = try makeIndexSortFilterContext(
                    addingRows: """
                        const optionalButton = root.append(makeElement('button', [], { sort: '\(key)', first: 'descending' }, {}));
                        const regionButton = root.append(makeElement('button', [], { sort: 'regionPercent', first: 'ascending' }, {}));
                        """)
                context.evaluateScript(
                    """
                    optionalButton.dispatch('click');
                    optionalButton.hidden = true;
                    window.dispatch('resize');
                    """)
                let fallback = key.hasPrefix("region") ? "regionButton" : "percentButton"
                #expect(
                    context.evaluateScript("\(fallback).dataset.direction").toString()
                        == "ascending")
                #expect(context.evaluateScript("optionalButton.dataset.direction").toString() == "")
            }

            private func makeIndexSortFilterContext(addingRows: String = "") throws -> JSContext {
                let context = try #require(JSContext())
                var scriptError: String?
                context.exceptionHandler = { _, value in
                    scriptError = value?.toString()
                }
                let harness = #"""
                    function makeElement(tag, classes, dataset, attrs) {
                      const classSet = new Set(classes || []);
                      const listeners = {};
                      const el = {
                        tagName: tag.toUpperCase(),
                        classes: classSet,
                        dataset: Object.assign({}, dataset || {}),
                        attributes: Object.assign({}, attrs || {}),
                        hidden: false,
                        open: false,
                        value: '',
                        children: [],
                        parentElement: null,
                        append(child) {
                          if (child.parentElement) {
                            const idx = child.parentElement.children.indexOf(child);
                            if (idx !== -1) child.parentElement.children.splice(idx, 1);
                          }
                          child.parentElement = el;
                          el.children.push(child);
                          return child;
                        },
                        addEventListener(type, fn) { (listeners[type] ||= []).push(fn); },
                        dispatch(type) { (listeners[type] || []).forEach(fn => fn()); },
                        matches(sel) {
                          return sel.split('.').every((part, i) => {
                            if (!part) return true;
                            if (i === 0 && !sel.startsWith('.')) return el.tagName.toLowerCase() === part.toLowerCase();
                            return el.classes.has(part);
                          });
                        },
                        querySelectorAll(sel) {
                          const out = [];
                          const walk = node => {
                            for (const child of node.children) {
                              const matchesBtn = sel === 'button[data-sort]' && child.tagName === 'BUTTON' && 'sort' in child.dataset;
                              const matchesFolder = sel === 'details.module' && child.matches(sel);
                              const matchesScript = sel === '[data-needs-script]' && 'needsScript' in child.attributes;
                              if (matchesBtn || matchesScript || matchesFolder) out.push(child);
                              walk(child);
                            }
                          };
                          walk(el);
                          return out;
                        },
                        querySelector(sel) {
                          if (sel === '.modules') return list;
                          return null;
                        }
                      };
                      return el;
                    }

                    const root = makeElement('div', [], {}, {});
                    const nameButton = root.append(makeElement('button', [], { sort: 'name', first: 'ascending' }, {}));
                    const percentButton = root.append(makeElement('button', [], { sort: 'percent', first: 'ascending' }, {}));
                    const filterInput = root.append(makeElement('input', [], {}, { id: 'filter' }));
                    const status = root.append(makeElement('p', [], {}, { id: 'file-filter-status' }));
                    status.textContent = '';
                    const list = root.append(makeElement('div', ['modules'], {}, {}));

                    const moduleA = list.append(makeElement('details', ['module'], { name: 'A', percent: '75', folderPath: 'A' }, {}));
                    moduleA.append(makeElement('summary', [], {}, {}));
                    const moduleB = moduleA.append(makeElement('details', ['module'], { name: 'B', percent: '80', folderPath: 'A/B' }, {}));
                    moduleB.append(makeElement('summary', [], {}, {}));
                    const fileZ = moduleB.append(makeElement('a', ['row', 'file'], { name: 'Z.swift', percent: '50' }, {}));
                    const fileA = moduleB.append(makeElement('a', ['row', 'file'], { name: 'A.swift', percent: '90' }, {}));
                    const moduleC = moduleA.append(makeElement('details', ['module'], { name: 'C', percent: '60', folderPath: 'A/C' }, {}));
                    moduleC.append(makeElement('summary', [], {}, {}));
                    moduleC.append(makeElement('a', ['row', 'file'], { name: 'D.swift', percent: '60' }, {}));

                    globalThis.window = makeElement('window', [], {}, {});
                    globalThis.location = { pathname: '/reports/one/index.html' };
                    const storage = {};
                    globalThis.localStorage = {
                      getItem: key => storage[key] ?? null,
                      setItem: (key, value) => storage[key] = String(value)
                    };
                    globalThis.getComputedStyle = el => ({ display: el.hidden ? 'none' : 'block' });
                    globalThis.document = {
                      querySelector: sel => root.querySelector(sel),
                      querySelectorAll: sel => root.querySelectorAll(sel),
                      getElementById: id => ({ filter: filterInput, 'file-filter-status': status })[id] || null
                    };
                    """#
                context.evaluateScript(harness)
                context.evaluateScript(addingRows)
                context.evaluateScript(EmbeddedWebAssets.Scripts.indexSortFilter)
                if let scriptError {
                    Issue.record("JS setup error: \(scriptError)")
                }
                return context
            }
        #endif
    }
}
