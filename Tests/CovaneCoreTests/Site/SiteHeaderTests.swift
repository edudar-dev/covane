import Testing

@testable import CovaneCore

extension Site {
    @Suite struct SiteHeaderTests {
        private func header(
            _ tab: SiteHeader.Tab = .coverage, hasTestsPage: Bool = true, title: String = "Kit",
            rootPath: String = ""
        ) -> String {
            SiteHeader(
                title: title, currentTab: tab, hasTestsPage: hasTestsPage, rootPath: rootPath
            ).html
        }

        @Test func theProjectNameIsTheEscapedHeading() {
            #expect(header(title: "Kit & Tools").contains("Kit &amp; Tools</h1>"))
        }

        @Test func theCurrentTabIsMarkedAndTheOtherIsPlainLink() {
            #expect(
                header(.coverage).contains(
                    #"<a href="index.html" aria-current="page">Coverage</a><a href="tests.html">Tests</a>"#
                )
            )
            #expect(
                header(.tests).contains(
                    #"<a href="index.html">Coverage</a><a href="tests.html" aria-current="page">Tests</a>"#
                )
            )
        }

        @Test func theTabsLinkThroughTheRootPath() {
            let html = header(rootPath: "../../")

            #expect(html.contains(#"href="../../index.html""#))
            #expect(html.contains(#"href="../../tests.html""#))
        }

        @Test func withoutATestsPageOnlyTheCoverageTabShows() {
            let html = header(hasTestsPage: false)

            #expect(html.contains(">Coverage</a>"))
            #expect(!html.contains("Tests"))
        }

        @Test func headerShowsShortCommitAndEscapedSubject() {
            let html = SiteHeader(
                title: "Kit", currentTab: .coverage, hasTestsPage: false, rootPath: "",
                run: ReportHeader(commit: "abc123456789", subject: "Fix <sorting> & filtering")
            ).html
            #expect(html.contains("abc1234 · Fix &lt;sorting&gt; &amp; filtering"))
        }

        @Test func headerLinksHistoryRelativeToTheReportRoot() {
            let html = SiteHeader(
                title: "Kit", currentTab: .coverage, hasTestsPage: false, rootPath: "../../",
                run: ReportHeader(historyPath: "../index.html")
            ).html
            #expect(html.contains(#"<a href="../../../index.html">History</a>"#))
        }

        @Test func pageTitleUsesFirstLineAndSkipsBlankCommitSubject() {
            let multiLine = SiteHeader(
                title: "Kit", currentTab: .coverage, hasTestsPage: false, rootPath: "",
                run: ReportHeader(commit: "abc1234", subject: "  First line  \nSecond line")
            ).pageTitle
            let blankSubject = SiteHeader(
                title: "Kit", currentTab: .coverage, hasTestsPage: false, rootPath: "",
                run: ReportHeader(commit: "abc1234", subject: "   \n  ")
            ).pageTitle

            #expect(multiLine == "Coverage · abc1234 · First line · Kit")
            #expect(blankSubject == "Coverage · abc1234 · Kit")
        }

        @Test func standaloneHeaderOmitsHistoryAndEmptyRunDetails() {
            let html = header()
            #expect(!html.contains("History"))
            #expect(!html.contains(#"class="run""#))
        }

    }
}
