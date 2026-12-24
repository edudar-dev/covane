import Foundation
import Testing

@testable import CovaneCore

extension Site {
    @Suite struct UnavailablePageTests {
        /// 2026-12-01T08:30:00Z
        private let buildDate = Date(timeIntervalSince1970: 1_796_113_800)

        private func page(
            reason: String = "Package tests failed", commit: String? = "abc1234",
            subject: String? = "Fix sorting", title: String = "Kit"
        ) -> String {
            UnavailablePage(title: title, reason: reason, commit: commit, subject: subject).html
        }

        @Test func thePageUsesTheReportLayoutWithMetricCardsAndReasonHeading() {
            let html = page().withCompactHTMLLayout

            #expect(html.contains(#"<div class="with-rail"><div class="rail">"#))
            #expect(
                html.contains(
                    #"<article class="metric"><h2>Line coverage</h2><p class="value">—</p><p class="detail">No data for this run</p></article>"#
                ))
            #expect(
                html.contains(
                    #"<article class="metric"><h2>Region coverage</h2><p class="value">—</p><p class="detail">No data for this run</p></article>"#
                ))
            #expect(html.contains("<h2>Package tests failed</h2>"))
            #expect(!html.contains("Coverage unavailable"))
            #expect(!html.contains(#"<p class="reason">"#))
        }

        @Test func thePageListsWhereToGoNext() {
            let html = UnavailablePage(
                title: "Kit", reason: "Failed", commit: nil, subject: nil,
                links: UnavailableLinks(runURL: "https://ci.example/run"), hasTestResults: true
            ).html.withCompactHTMLLayout

            #expect(
                html.contains(
                    #"<p class="nodata-links"><a href="tests.html">All test results</a>"#
                        + #"<a href="https://ci.example/run">View CI run</a>"#
                        + #"<span>No earlier run has data</span></p>"#))
        }

        @Test func thePageShowsTheProjectTheCommitAndTheSubject() {
            let html = page()

            #expect(html.contains("<title>Coverage · abc1234 · Fix sorting · Kit</title>"))
            #expect(html.contains(#"<h1 class="site-title">Kit</h1>"#))
            #expect(html.contains("abc1234"))
            #expect(html.contains("Fix sorting"))
        }

        @Test func thePageLeavesOutTheCommitAndSubjectWhenNotGiven() {
            let html = page(commit: nil, subject: nil)

            #expect(html.contains("<title>Coverage · Kit</title>"))
            #expect(!html.contains("abc1234"))
            #expect(!html.contains("Fix sorting"))
        }

        @Test func thePageKeepsTabsAndLinksTheStylesheet() {
            let html = page()

            #expect(html.contains(#"class="tabs""#))
            #expect(html.contains(#"<link rel="stylesheet" href="report.css">"#))
        }

        @Test func theReasonTheSubjectAndTheTitleAreEscaped() {
            let html = page(
                reason: "<script>alert(1)</script> & more", subject: "<b>x</b>", title: "<i>Kit</i>"
            )

            #expect(!html.contains("<script>alert"))
            #expect(html.contains("&lt;script&gt;alert(1)&lt;/script&gt; &amp; more"))
            #expect(html.contains("&lt;b&gt;x&lt;/b&gt;"))
            #expect(html.contains("&lt;i&gt;Kit&lt;/i&gt;"))
        }

        @Test func theSiteHoldsThePageTheTotalsAndTheStylesheet() throws {
            let site = try UnavailableSite(
                title: "Kit", reason: "Package tests failed", commit: "abc1234", subject: nil,
                date: buildDate)

            #expect(
                site.files.map(\.path) == ["index.html", "totals.json", "report.css", "tests.html"])
            #expect(site.files[0].contents.contains("Package tests failed"))
            #expect(site.files[2].contents == SiteStylesheet.contents)
        }

        @Test func theSitesTotalsRecordTheReasonAndNoCoverage() throws {
            let site = try UnavailableSite(
                title: "Kit", reason: "Package tests failed", commit: "abc1234", subject: "Fix",
                date: buildDate)

            let totals = try RunTotals(json: Data(site.files[1].contents.utf8))

            #expect(totals.unavailable == "Package tests failed")
            #expect(totals.commit == "abc1234")
            #expect(totals.subject == "Fix")
            #expect(totals.date == buildDate)
            #expect(totals.lines == RunTotals.Lines(covered: 0, total: 0))
            #expect(totals.modules.isEmpty)
        }

        @Test func unavailableLinksToTheCIRunAndPreviousReport() {
            let html = UnavailablePage(
                title: "Kit", reason: "Tests failed", commit: "abc1234", subject: nil,
                links: UnavailableLinks(
                    runURL: "https://ci.example/run?a=1&b=2",
                    previousReportPath: "../def5678/index.html", historyPath: "../index.html")
            ).html
            #expect(html.contains("https://ci.example/run?a=1&amp;b=2"))
            #expect(html.contains("../def5678/index.html"))
            #expect(html.withPlainTabs.contains(">History</a>"))
        }

        @Test func unavailableSaysWhenNoEarlierRunHasData() {
            #expect(page().contains("No earlier run has data"))
        }

        @Test func unavailableWritesGroupedTestsAndTheirTotals() throws {
            let results = try TestResults(
                junitXML: Data(
                    #"<testsuite name="KitTests"><testcase name="broken"><failure message="Oops"/></testcase></testsuite>"#
                        .utf8), label: "unit")
            let site = try UnavailableSite(
                title: "Kit", reason: "Tests failed", commit: nil,
                subject: nil, date: buildDate, results: results)
            let index = site.files[0].contents.withCompactHTMLLayout
            let tests = site.files.first { $0.path == "tests.html" }?.contents ?? ""
            let totals = try RunTotals(json: Data(site.files[1].contents.utf8))
            #expect(tests.contains("unit"))
            #expect(index.contains(#"<section class="failures"><h2>Failures</h2>"#))
            #expect(index.contains(#"<article class="failure" id="failure-0">"#))
            #expect(index.contains("<h3>KitTests · broken</h3><p>Oops</p>"))
            #expect(index.contains(#"<a href="tests.html">All test results</a>"#))
            #expect(totals.tests == results.counts)
            #expect(totals.hasTestsPage == true)
            #expect(totals.testGroups?.first?.label == "unit")
        }

        @Test func unavailableOptionsReadCIRunAndLabelledInputs() throws {
            let extra = [
                "--run-url", "https://ci.example/run", "--junit", "unit=a.xml", "--junit",
                "smoke=b.xml",
            ]
            let unavailable = try UnavailableOptions(
                arguments: ["--output", "site", "--reason", "Failed"] + extra)
            let publish = try PublishOptions(
                arguments: ["--site", "site", "--pages-branch", "pages"] + extra)
            #expect(unavailable.runURL == "https://ci.example/run")
            #expect(unavailable.junitInputs.map(\.label) == ["unit", "smoke"])
            #expect(publish.runURL == unavailable.runURL)
            #expect(publish.junitInputs == unavailable.junitInputs)
        }

        @Test func unavailableRejectsAnExecutableRunURL() {
            #expect(throws: ReportOptionsError.invalidRunURL("javascript:alert(1)")) {
                try PublishOptions(arguments: [
                    "--site", "site", "--pages-branch", "pages", "--run-url", "javascript:alert(1)",
                ])
            }
        }

        @Test func unavailableLinksToNewestRetainedRunWithCoverage() {
            let good = RunTotals(commit: "abc1234", date: buildDate, tests: nil, files: [])
            let missing = RunTotals(
                unavailableBecause: "Failed", commit: "def5678", subject: nil,
                date: buildDate.addingTimeInterval(1))
            let links = UnavailableLinks(
                runURL: nil,
                publishedRuns: [
                    HistoryRun(folder: "abc1234", totals: good),
                    HistoryRun(folder: "def5678", totals: missing),
                ])
            #expect(links.previousReportPath == "../abc1234/index.html")
            #expect(links.previousRunLabel == "abc1234")
            let html = UnavailablePage(
                title: "Kit", reason: "Failed", commit: "def5678", subject: nil, links: links
            ).html
            #expect(
                html.contains(
                    #"<a href="../abc1234/index.html">Last run with coverage: abc1234</a>"#))
        }

        @Test func unavailableHasAnEmptyTestsPageWithoutResults() throws {
            let site = try UnavailableSite(
                title: "Kit", reason: "Not run", commit: nil, subject: nil, date: buildDate)
            #expect(
                site.files.last?.contents.contains(#"<p class="reason">Not run</p>"#) == true)
        }

        // Nested `.failures h2` inside `<section class="no-data">` must keep the same
        // heading typography as on `tests.html` instead of inheriting `.no-data`'s display
        // line-height and letter-spacing.
        @Test func theNoDataHeadingStyleTargetsOnlyTheDirectHeading() {
            let css = SiteStylesheet.contents
            #expect(css.contains("\n.no-data > h2 {"))
            #expect(!css.contains("\n.no-data h2 {"))
        }

    }
}
