import Foundation
import Testing

@testable import CovaneCore

extension Site {
    /// What every generated page shares around its content.
    @Suite struct ReportShellTests {
        /// 2026-12-17T04:26:53Z
        private let buildDate = Date(timeIntervalSince1970: 1_797_481_613)

        private var run: ReportHeader {
            ReportHeader(
                commit: "abc1234", subject: "Fix sorting", date: buildDate,
                historyPath: "../index.html")
        }

        private var coveragePage: String {
            IndexPage(
                title: "Kit",
                files: [
                    FileTotals(
                        relativePath: "A.swift", lines: LineSummary(count: 2, covered: 1))
                ], tests: nil, commit: "abc1234", subject: "Fix sorting", date: buildDate,
                historyPath: "../index.html"
            ).html
        }

        private var pages: [(name: String, html: String)] {
            get throws {
                let history = try HistoryPage(
                    title: "Kit",
                    runs: [
                        HistoryRun(
                            folder: "abc1234",
                            totals: RunTotals(
                                commit: "abc1234", subject: nil, date: buildDate, tests: nil,
                                files: []))
                    ]
                ).html
                return [
                    ("coverage", coveragePage),
                    (
                        "tests",
                        TestsPage(title: "Kit", results: TestResults(merging: []), run: run).html
                    ),
                    (
                        "source",
                        SourcePage(
                            relativePath: "A.swift", siteTitle: "Kit", hasTestsPage: false,
                            source: "let a = 1\n", coverage: [], run: run
                        ).html
                    ),
                    (
                        "unavailable",
                        UnavailablePage(
                            title: "Kit", reason: "Broken", commit: "abc1234", subject: nil,
                            date: buildDate
                        ).html
                    ),
                    ("history", history),
                ]
            }
        }

        @Test func theBylineSitsBetweenTheMastheadAndTheContentOnRunPages() throws {
            for (name, html) in try pages where name != "history" {
                let masthead = try #require(html.range(of: "</header>"))
                let byline = try #require(html.range(of: #"<div class="byline">"#))
                let content = try #require(html.range(of: "<main>"))
                #expect(masthead.upperBound <= byline.lowerBound, "\(name) byline after masthead")
                #expect(byline.upperBound < content.lowerBound, "\(name) byline before content")
                #expect(html.contains("17 Dec 2026 · 04:26 UTC") || name == "unavailable")
            }
        }

        @Test func theUnavailablePageShowsTheBuildTimeToo() throws {
            let html = try #require(try pages.first { $0.name == "unavailable" }).html

            #expect(html.contains("17 Dec 2026 · 04:26 UTC"))
        }

        @Test func theHistoryPageHasNoRunByline() throws {
            let html = try #require(try pages.first { $0.name == "history" }).html

            #expect(!html.contains(#"class="byline""#))
        }

        @Test func theBuiltSiteStampsEveryRunPageWithTheBuildTime() throws {
            let export = try CoverageExport(
                json: Data(
                    (#"{"type": "llvm.coverage.json.export", "version": "3.0.1", "data": [{"files": ["#
                        + #"{"filename": "/c/Sources/A.swift", "segments": [[1, 1, 1, true, true, false],"#
                        + #"[1, 2, 0, false, false, false]]}]}]}"#).utf8))
            let site = try CoverageSite(
                export: export, sourceRoots: [SourceRoot(folder: "/c/Sources")], title: "Kit",
                tests: .results(
                    TestResults(cases: [
                        TestResults.TestCase(
                            suite: "S", name: "a()", seconds: nil, outcome: .passed)
                    ])),
                commit: "abc1234", date: buildDate, readSource: { _ in "let a = 1\n" })

            for path in ["index.html", "tests.html", "coverage/A.swift.html"] {
                let html = try #require(site.files.first { $0.path == path }).contents
                #expect(html.contains("17 Dec 2026 · 04:26 UTC"), "\(path) byline time")
            }
        }
    }
}
