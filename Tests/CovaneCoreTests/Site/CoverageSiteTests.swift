import Foundation
import Testing

@testable import CovaneCore

@Suite enum Site {}

extension Site {
    @Suite struct CoverageSiteTests {
        private struct MissingSource: Error, Equatable {
            let path: String
        }

        /// An export of the given files, each covered from line 1 to `lastLine` with count 1.
        private func export(_ files: [(path: String, lastLine: Int)]) throws -> CoverageExport {
            let entries = files.map { file in
                #"{"filename": "\#(file.path)", "segments": [[1, 1, 1, true, true, false], "#
                    + #"[\#(file.lastLine), 2, 0, false, false, false]]}"#
            }
            let json =
                #"{"type": "llvm.coverage.json.export", "version": "3.0.1", "data": [{"files": ["#
                + entries.joined(separator: ",") + "]}]}"
            return try CoverageExport(json: Data(json.utf8))
        }

        private let sources = [
            "/checkout/Sources/Core/Model.swift": "struct Model<T> {\n    let value: T\n}\n",
            "/checkout/Sources/App/View.swift": "let view = 1\nlet other = 2\n",
            "/checkout/App/AppDelegate.swift": "let delegate = 1\n",
            "/checkout/App/Views/MainView.swift": "let mainView = 1\n",
            "/checkout/SourcesExtra/Tool.swift": "let tool = 1\n",
            "/checkout/OtherSources/Core/Model.swift": "let duplicate = 1\n",
        ]

        private func readSource(_ path: String) throws -> String {
            guard let source = sources[path] else { throw MissingSource(path: path) }
            return source
        }

        private func site(
            _ files: [(path: String, lastLine: Int)],
            sourceRoots: [SourceRoot] = [SourceRoot(folder: "/checkout/Sources")],
            tests: TestRun? = nil
        ) throws -> CoverageSite {
            try CoverageSite(
                export: export(files), sourceRoots: sourceRoots, title: "Kit coverage",
                tests: tests,
                commit: "abc1234", date: Date(timeIntervalSince1970: 0),
                readSource: readSource)
        }

        private let bothFiles = [
            (path: "/checkout/Sources/Core/Model.swift", lastLine: 3),
            (path: "/checkout/Sources/App/View.swift", lastLine: 2),
        ]

        @Test func incompleteCoverageSitePropagatesBannerAndSuppressesDeltas() throws {
            let baseline = RunTotals(
                commit: "old1234", date: Date(timeIntervalSince1970: 0), tests: nil,
                files: [
                    FileTotals(
                        relativePath: "Core/Model.swift", lines: LineSummary(count: 3, covered: 1))
                ])
            let results = TestResults(cases: [
                TestResults.TestCase(
                    suite: "KitTests", name: "a()", seconds: nil,
                    outcome: .failed(message: "boom", details: ""))
            ])
            let site = try CoverageSite(
                export: export(bothFiles),
                sourceRoots: [SourceRoot(folder: "/checkout/Sources")], title: "Kit coverage",
                tests: .results(results), commit: "abc1234", date: Date(timeIntervalSince1970: 10),
                baseline: baseline, incompleteCoverage: true, readSource: readSource)

            let index = try #require(site.files.first { $0.path == IndexPage.sitePath }).contents
            let source = try #require(
                site.files.first { $0.path == "coverage/Core/Model.swift.html" }
            ).contents
            #expect(index.contains("Tests failed: coverage may be incomplete."))
            #expect(!index.contains("has-baseline"))
            #expect(source.contains("Tests failed: coverage may be incomplete."))
            #expect(source.contains(#"<a href="../../tests.html">View test results</a>"#))
            #expect(site.jobSummary.contains("Tests failed: coverage may be incomplete."))
            #expect(!site.jobSummary.contains("since the baseline"))
        }

        @Test func incompleteCoverageIsRecordedInTotalsJSON() throws {
            let site = try CoverageSite(
                export: export(bothFiles),
                sourceRoots: [SourceRoot(folder: "/checkout/Sources")], title: "Kit coverage",
                tests: nil, commit: "abc1234", date: Date(timeIntervalSince1970: 0),
                incompleteCoverage: true, readSource: readSource)

            let totalsFile = try #require(site.files.first { $0.path == RunTotals.fileName })
            let totals = try RunTotals(json: Data(totalsFile.contents.utf8))
            #expect(totals.incompleteCoverage == true)
        }

        @Test func configuredThresholdsApplyAcrossReportPages() throws {
            let json = """
                {"type":"llvm.coverage.json.export","version":"3.0.1","data":[{"files":[{
                "filename":"/checkout/Sources/Kit/A.c",
                "segments":[[1,1,1,true,true,false],[3,1,0,true,true,false],[4,2,0,false,false,false]],
                "summary":{"regions":{"count":4,"covered":3}},
                "branches":[[1,1,1,2,1,0,0,0,6]],
                "mcdc_records":[[1,1,1,2,1,0,0,0,5,[true,false,false,false]]]
                }]}]}
                """
            let appearance = try ReportAppearance(
                settings: Data(
                    #"{"coverageThresholds":{"high":70,"medium":50}}"#.utf8))
            let site = try CoverageSite(
                export: CoverageExport(json: Data(json.utf8)),
                sourceRoots: [SourceRoot(folder: "/checkout/Sources")], title: "Kit",
                tests: nil, commit: nil, date: Date(timeIntervalSince1970: 0),
                appearance: appearance,
                readSource: { _ in "a\nb\nc\nd\n" })
            let index = try #require(site.files.first { $0.path == "index.html" }).contents
            #expect(index.contains("70% and up"))
            #expect(index.contains("50% and up"))
            #expect(index.contains("below 50%"))
            #expect(index.contains(#"<span class="percent medium">50.0%</span>"#))
            #expect(index.contains(#"<span class="percent high">75.0%</span>"#))
            #expect(index.contains(#"<span class="conditions"><span class="percent low">25.0%"#))
            #expect(index.contains(#"<span class="branches"><span class="percent medium">50.0%"#))
            #expect(index.contains(#"<span class="fill medium" style="width: 56.2%">"#))
            let source = try #require(site.files.first { $0.path == "coverage/Kit/A.c.html" })
                .contents
            #expect(
                source.components(separatedBy: #"<p class="value percent high">75.0%</p>"#).count
                    == 3)
            let totals = try #require(site.files.first { $0.path == RunTotals.fileName }).contents
            let history = try HistoryPage(
                title: "Kit",
                runs: [HistoryRun(folder: "run", totals: RunTotals(json: Data(totals.utf8)))],
                thresholds: appearance.thresholds
            ).html.withCompactHTMLLayout
            #expect(
                history.contains(#"<td class="lines"><span class="percent high">75.0%</span>"#))
            #expect(
                history.contains(#"<td class="regions"><span class="percent high">75.0%</span>"#))
        }

        @Test func theSiteHasTheIndexTheStylesheetAndAPagePerFile() throws {
            let site = try site(bothFiles)

            #expect(
                site.files.map(\.path).sorted() == [
                    "coverage/App/View.swift.html", "coverage/Core/Model.swift.html", "index.html",
                    "report.css", "totals.json",
                ])
            #expect(
                site.files.first { $0.path == "report.css" }?.contents == SiteStylesheet.contents)
        }

        @Test func totalsJSONHoldsTheRunsCommitDateAndLines() throws {
            let site = try site(bothFiles)

            let contents = try #require(
                site.files.first { $0.path == RunTotals.fileName }?.contents)
            let totals = try RunTotals(json: Data(contents.utf8))
            #expect(totals.commit == "abc1234")
            #expect(totals.date == Date(timeIntervalSince1970: 0))
            #expect(totals.modules.map(\.name) == ["App", "Core"])
        }

        @Test func totalsJSONHoldsTheCommitSubjectWhenGiven() throws {
            let site = try CoverageSite(
                export: export(bothFiles), sourceRoots: [SourceRoot(folder: "/checkout/Sources")],
                title: "Kit", tests: nil, commit: "abc1234", subject: "Fix sorting",
                date: Date(timeIntervalSince1970: 0), readSource: readSource)

            let contents = try #require(
                site.files.first { $0.path == RunTotals.fileName }?.contents)
            #expect(try RunTotals(json: Data(contents.utf8)).subject == "Fix sorting")
        }

        @Test func aBaselineAddsTheChangeColumnToTheIndex() throws {
            let baseline = RunTotals(
                commit: nil, date: Date(timeIntervalSince1970: 0), tests: nil,
                files: [
                    FileTotals(
                        relativePath: "App/View.swift", lines: LineSummary(count: 2, covered: 1))
                ])
            let site = try CoverageSite(
                export: export(bothFiles), sourceRoots: [SourceRoot(folder: "/checkout/Sources")],
                title: "Kit", tests: nil, commit: nil, date: Date(timeIntervalSince1970: 0),
                baseline: baseline, readSource: readSource)

            let index = try #require(site.files.first { $0.path == "index.html" })
            #expect(index.contents.contains(#"<span class="change up">+50.0</span>"#))
            #expect(index.contents.contains(#"<span class="change new">new</span>"#))
            #expect(site.jobSummary.contains("since the baseline."))
        }

        @Test func pagesShowTheSourceTextAndTheIndexListsEveryModule() throws {
            let site = try site(bothFiles)

            let page = try #require(
                site.files.first { $0.path == "coverage/Core/Model.swift.html" })
            #expect(page.contents.contains("struct Model&lt;T&gt; {"))
            let index = try #require(site.files.first { $0.path == "index.html" })
            #expect(index.contents.contains(#"data-name="App""#))
            #expect(index.contents.contains(#"data-name="Core""#))
        }

        @Test func theJobSummaryCoversTheSameFiles() throws {
            let site = try site(bothFiles)

            #expect(site.jobSummary.contains("| App | 100.0% | 0 | 2 |"))
            #expect(site.jobSummary.contains("| Core | 100.0% | 0 | 3 |"))
            #expect(site.jobSummary.hasPrefix("### Coverage at abc1234"))
        }

        @Test func aTrailingSlashOnTheSourcesRootChangesNothing() throws {
            let site = try site(bothFiles, sourceRoots: [SourceRoot(folder: "/checkout/Sources/")])

            #expect(site.files.contains { $0.path == "coverage/App/View.swift.html" })
        }

        private let outsideFile = (path: "/elsewhere/Tool.swift", lastLine: 1)

        @Test func aFileOutsideTheSourcesGetsNoPageAndIsNotRead() throws {
            let site = try site(bothFiles + [outsideFile])

            #expect(
                site.files.map(\.path).filter { $0.hasPrefix("coverage/") }.sorted() == [
                    "coverage/App/View.swift.html", "coverage/Core/Model.swift.html",
                ])
        }

        @Test func aFileOutsideTheSourcesIsLeftOutOfTheTotals() throws {
            let withOutsideFile = try site(bothFiles + [outsideFile])
            let without = try site(bothFiles)

            #expect(withOutsideFile.files == without.files)
        }

        @Test func filesOutsideTheSourcesAreCounted() throws {
            #expect(try site(bothFiles + [outsideFile]).filesOutsideSources == 1)
        }

        @Test func aFolderSharingTheSourcesNameAsAPrefixIsOutside() throws {
            let sibling = (path: "/checkout/SourcesExtra/Tool.swift", lastLine: 1)

            #expect(try site(bothFiles + [sibling]).filesOutsideSources == 1)
        }

        @Test func anExportWithNoFileInTheSourcesFails() {
            #expect(throws: CoverageSiteError.noFilesInSources(folders: ["/checkout/Sources"])) {
                try site([outsideFile])
            }
        }

        @Test func aSourceShorterThanItsCoverageIsRejected() {
            #expect(
                throws: CoverageSiteError.sourceChanged(
                    path: "/checkout/Sources/App/View.swift", sourceLines: 2, coveredLine: 5)
            ) {
                try site([(path: "/checkout/Sources/App/View.swift", lastLine: 5)])
            }
        }

        @Test func aMissingSourceFailsWithTheReadersError() {
            #expect(throws: MissingSource(path: "/checkout/Sources/App/Gone.swift")) {
                try site([(path: "/checkout/Sources/App/Gone.swift", lastLine: 1)])
            }
        }

        @Test func theTitleReachesTheIndexAndEverySourcePage() throws {
            let site = try site(bothFiles)

            let pages = site.files.filter { $0.path.hasSuffix(".html") }
            #expect(pages.count == bothFiles.count + 1)
            for page in pages {
                #expect(page.contents.contains("Kit coverage</title>"), "\(page.path)")
            }
        }

        @Test func testResultsAddTheTestsPageAndTheIndexLinksIt() throws {
            let results = TestResults(cases: [
                TestResults.TestCase(suite: "KitTests", name: "a()", seconds: nil, outcome: .passed)
            ])
            let site = try site(bothFiles, tests: .results(results))

            let tests = try #require(site.files.first { $0.path == "tests.html" })
            #expect(
                tests.contents
                    == TestsPage(
                        title: "Kit coverage", results: results,
                        run: ReportHeader(commit: "abc1234", date: Date(timeIntervalSince1970: 0))
                    ).html)
            let index = try #require(site.files.first { $0.path == "index.html" })
            #expect(index.contents.withPlainTabs.contains(#"<a href="tests.html">Tests</a>"#))
            #expect(site.jobSummary.contains("**1 test**"))
            let saved = try #require(site.files.first { $0.path == RunTotals.fileName })
            #expect(try RunTotals(json: Data(saved.contents.utf8)).hasTestsPage == true)
        }

        @Test func testCountsAloneWriteNoTestsPageAndNoLink() throws {
            let site = try site(
                bothFiles, tests: .counts(TestCounts(total: 3, failed: 0, skipped: 0)))

            #expect(!site.files.contains { $0.path == "tests.html" })
            let index = try #require(site.files.first { $0.path == "index.html" })
            #expect(!index.contents.contains("3 tests"))
            #expect(site.jobSummary.contains("**3 tests**: 3 passed"))
            #expect(!index.contents.contains("tests.html"))
            let saved = try #require(site.files.first { $0.path == RunTotals.fileName })
            #expect(try RunTotals(json: Data(saved.contents.utf8)).hasTestsPage == false)
        }

        @Test func sourcePagesLinkTheTestsTabOnlyWithATestsPage() throws {
            let results = TestResults(cases: [
                TestResults.TestCase(suite: "KitTests", name: "a()", seconds: nil, outcome: .passed)
            ])
            let withResults = try site(bothFiles, tests: .results(results))
            let withoutTests = try site(bothFiles)

            let sourcePath =
                try #require(bothFiles.first).path.replacingOccurrences(
                    of: "/checkout/Sources/", with: "coverage/") + ".html"
            let withPage = try #require(withResults.files.first { $0.path == sourcePath })
            let withoutPage = try #require(withoutTests.files.first { $0.path == sourcePath })
            #expect(
                withPage.contents.withPlainTabs.contains(#"<a href="../../tests.html">Tests</a>"#))
            #expect(!withoutPage.contents.withPlainTabs.contains(">Tests</a>"))
        }

        @Test func everyReportPageSharesRunDetailsAndHistoryDestination() throws {
            let results = TestResults(cases: [])
            let site = try CoverageSite(
                export: export(bothFiles), sourceRoots: [SourceRoot(folder: "/checkout/Sources")],
                title: "Kit", tests: .results(results), commit: "abc123456789",
                subject: "Fix <sorting>",
                date: Date(timeIntervalSince1970: 0), historyPath: "../index.html",
                readSource: readSource)
            let pages = site.files.filter { $0.path.hasSuffix(".html") }
            #expect(pages.count == bothFiles.count + 2)
            for page in pages {
                #expect(page.contents.contains("abc1234 · Fix &lt;sorting&gt;"))
                let root = String(
                    repeating: "../", count: page.path.split(separator: "/").count - 1)
                #expect(
                    page.contents.withPlainTabs.contains(
                        #"href="\#(root)../index.html">History</a>"#))
            }
        }

        @Test func siteTrendAppendsCurrentCoverageAndReplacesTheSameCommit() throws {
            let previous = [0, 1, 2].map { index in
                RunTotals(
                    commit: index == 2 ? "current" : "old\(index)",
                    date: Date(timeIntervalSince1970: Double(index)), tests: nil,
                    files: [
                        FileTotals(
                            relativePath: "Core/Model.swift",
                            lines: LineSummary(count: 2, covered: index))
                    ])
            }
            let report = try CoverageSite(
                export: export(bothFiles), sourceRoots: [SourceRoot(folder: "/checkout/Sources")],
                title: "Kit", tests: nil, commit: "current", date: Date(timeIntervalSince1970: 3),
                publishedRuns: previous, readSource: readSource)
            let index = try #require(report.files.first { $0.path == IndexPage.sitePath })
            #expect(
                index.contents.contains(
                    #"d="M 4.00,28.00 C 22.67,24.00 41.33,20.00 60.00,16.00 C 78.67,12.00 97.33,8.00 116.00,4.00""#
                ))
        }

        @Test func totalsJSONKeepsNamedTestGroupCountsAndAggregateFailures() throws {
            let passed = Data(#"<testsuite><testcase name="pass"/></testsuite>"#.utf8)
            let failed = Data(
                #"<testsuite><testcase name="fail"><failure/></testcase></testsuite>"#.utf8)
            let results = TestResults(merging: [
                try TestResults(junitXML: passed, label: "unit"),
                try TestResults(junitXML: failed, label: "smoke"),
            ])
            let report = try site(bothFiles, tests: .results(results))
            let json = try #require(report.files.first { $0.path == RunTotals.fileName }?.contents)
            let totals = try RunTotals(json: Data(json.utf8))
            #expect(totals.testGroups?.map(\.label) == ["unit", "smoke"])
            #expect(totals.testGroups?.map(\.counts.failed) == [0, 1])
            #expect(totals.tests == TestCounts(total: 2, failed: 1, skipped: 0))
        }

        @Test func coverageSiteOmitsCaseDurationSumsAndKeepsBaselineCountChanges() throws {
            let xml = Data(#"<testsuite><testcase name="pass" time="1.5"/></testsuite>"#.utf8)
            let results = try TestResults(junitXML: xml, label: "unit")
            let baseline = RunTotals(
                commit: "0000001", date: Date(timeIntervalSince1970: 1),
                tests: TestCounts(total: 2, failed: 0, skipped: 0), files: [],
                testGroups: [
                    RunTotals.TestGroup(
                        label: "unit", counts: TestCounts(total: 2, failed: 0, skipped: 0),
                        seconds: 1.7)
                ])
            let report = try CoverageSite(
                export: export(bothFiles), sourceRoots: [SourceRoot(folder: "/checkout/Sources")],
                title: "Kit", tests: .results(results), commit: "abc1234",
                date: Date(timeIntervalSince1970: 2), baseline: baseline, readSource: readSource)

            let json = try #require(report.files.first { $0.path == RunTotals.fileName }?.contents)
            let totals = try RunTotals(json: Data(json.utf8))
            #expect(totals.testGroups?.first?.seconds == nil)

            let testsHTML = try #require(
                report.files.first { $0.path == TestsPage.sitePath }?.contents)
            #expect(testsHTML.contains(#"<span class="change down">-1</span>"#))
            #expect(!testsHTML.contains("-0.2s"))
        }

        @Test func labelledSourceRootAssignsAllFilesToThatModule() throws {
            let appFiles = [
                (path: "/checkout/App/AppDelegate.swift", lastLine: 1),
                (path: "/checkout/App/Views/MainView.swift", lastLine: 1),
            ]
            let report = try site(
                appFiles, sourceRoots: [SourceRoot(label: "TwinPanes", folder: "/checkout/App")])

            let paths = report.files.map(\.path).filter { $0.hasPrefix("coverage/") }.sorted()
            #expect(
                paths == [
                    "coverage/TwinPanes/AppDelegate.swift.html",
                    "coverage/TwinPanes/Views/MainView.swift.html",
                ])
            let totalsJSON = try #require(
                report.files.first { $0.path == RunTotals.fileName }?.contents)
            let totals = try RunTotals(json: Data(totalsJSON.utf8))
            #expect(totals.modules.map(\.name) == ["TwinPanes"])
        }

        @Test func mixedLabelledAndUnlabelledSourceRootsPreserveModulesAndCountOutside() throws {
            let mixedFiles =
                bothFiles + [
                    (path: "/checkout/App/AppDelegate.swift", lastLine: 1),
                    outsideFile,
                ]
            let report = try site(
                mixedFiles,
                sourceRoots: [
                    SourceRoot(folder: "/checkout/Sources"),
                    SourceRoot(label: "TwinPanes", folder: "/checkout/App"),
                ])

            #expect(report.filesOutsideSources == 1)
            let totalsJSON = try #require(
                report.files.first { $0.path == RunTotals.fileName }?.contents)
            let totals = try RunTotals(json: Data(totalsJSON.utf8))
            #expect(totals.modules.map(\.name) == ["App", "Core", "TwinPanes"])
            #expect(
                report.files.contains { $0.path == "coverage/TwinPanes/AppDelegate.swift.html" })
            #expect(report.files.contains { $0.path == "coverage/Core/Model.swift.html" })
        }

        @Test func siblingSourceRootsWithSharedNamePrefixDoNotOverlap() throws {
            let siblingFiles =
                bothFiles + [(path: "/checkout/SourcesExtra/Tool.swift", lastLine: 1)]
            let report = try site(
                siblingFiles,
                sourceRoots: [
                    SourceRoot(folder: "/checkout/Sources"),
                    SourceRoot(label: "Tools", folder: "/checkout/SourcesExtra"),
                ])

            #expect(report.filesOutsideSources == 0)
            #expect(report.files.contains { $0.path == "coverage/Tools/Tool.swift.html" })
        }

        @Test(arguments: [
            ("/checkout/Sources", "/checkout/Sources/"),
            ("/checkout", "/checkout/Sources"),
            ("/checkout/Sources", "/checkout"),
        ])
        func overlappingSourceRootsAreRejected(first: String, second: String) {
            #expect(throws: CoverageSiteError.overlappingSourceRoots(first: first, second: second))
            {
                try site(
                    bothFiles,
                    sourceRoots: [SourceRoot(folder: first), SourceRoot(folder: second)])
            }
        }

        @Test func collidingRelativePathsAcrossSourceRootsAreRejected() {
            let collidingFiles = [
                (path: "/checkout/Sources/Core/Model.swift", lastLine: 3),
                (path: "/checkout/OtherSources/Core/Model.swift", lastLine: 1),
            ]
            #expect(
                throws: CoverageSiteError.duplicateRelativePath(
                    path: "Core/Model.swift",
                    first: "/checkout/Sources/Core/Model.swift",
                    second: "/checkout/OtherSources/Core/Model.swift")
            ) {
                try site(
                    collidingFiles,
                    sourceRoots: [
                        SourceRoot(folder: "/checkout/Sources"),
                        SourceRoot(folder: "/checkout/OtherSources"),
                    ])
            }
        }

        @Test func baselineNoticeReachesIndexAndJobSummaryWithoutChangingTotalsJSON() throws {
            let baselineSite = try CoverageSite(
                export: export(bothFiles),
                sourceRoots: [SourceRoot(folder: "/checkout/Sources")],
                title: "Kit coverage",
                tests: nil,
                commit: "abc1234",
                date: Date(timeIntervalSince1970: 0),
                baselineNotice: "Baseline fetch failed: 503",
                readSource: readSource)
            let plainSite = try site(bothFiles)

            let index = try #require(
                baselineSite.files.first { $0.path == IndexPage.sitePath }?.contents)
            #expect(index.contains("Baseline fetch failed: 503"))
            #expect(baselineSite.jobSummary.contains("Baseline fetch failed: 503"))

            let baselineTotals = try #require(
                baselineSite.files.first { $0.path == RunTotals.fileName }?.contents)
            let plainTotals = try #require(
                plainSite.files.first { $0.path == RunTotals.fileName }?.contents)
            #expect(baselineTotals == plainTotals)
        }

    }
}
