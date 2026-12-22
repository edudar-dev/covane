import Foundation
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
                header(.coverage).withPlainTabs.contains(
                    #"<a href="index.html" aria-current="page">Coverage</a><a href="tests.html">Tests</a>"#
                )
            )
            #expect(
                header(.tests).withPlainTabs.contains(
                    #"<a href="index.html">Coverage</a><a href="tests.html" aria-current="page">Tests</a>"#
                )
            )
        }

        @Test func eachTabHasAWordAndADecorativeIconToStandInForIt() {
            let html = SiteHeader(
                title: "Kit", currentTab: .coverage, hasTestsPage: true, rootPath: "",
                run: ReportHeader(historyPath: "../index.html")
            ).html

            for label in ["Coverage", "Tests", "History"] {
                #expect(html.contains(#"<span class="tab-label">\#(label)</span></a>"#))
            }
            let icons = html.components(separatedBy: #"<svg class="tab-icon""#).dropFirst()
            #expect(icons.count == 3)
            #expect(icons.allSatisfy { $0.prefix { $0 != ">" }.contains(#"aria-hidden="true""#) })
        }

        @Test func theTabsLinkThroughTheRootPath() {
            let html = header(rootPath: "../../")

            #expect(html.contains(#"href="../../index.html""#))
            #expect(html.contains(#"href="../../tests.html""#))
        }

        @Test func withoutATestsPageOnlyTheCoverageTabShows() {
            let html = header(hasTestsPage: false)

            #expect(html.withPlainTabs.contains(">Coverage</a>"))
            #expect(!html.contains("Tests"))
        }

        @Test func headerShowsShortCommitAndEscapedSubject() {
            let html = SiteHeader(
                title: "Kit", currentTab: .coverage, hasTestsPage: false, rootPath: "",
                run: ReportHeader(commit: "abc123456789", subject: "Fix <sorting> & filtering")
            ).bylineHTML
            #expect(html.contains("abc1234"))
            #expect(html.contains("Fix &lt;sorting&gt; &amp; filtering"))
        }

        @Test func headerLinksHistoryRelativeToTheReportRoot() {
            let html = SiteHeader(
                title: "Kit", currentTab: .coverage, hasTestsPage: false, rootPath: "../../",
                run: ReportHeader(historyPath: "../index.html")
            ).html
            #expect(html.withPlainTabs.contains(#"<a href="../../../index.html">History</a>"#))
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

        @Test func standaloneHeaderOmitsHistory() {
            let html = header()
            #expect(!html.contains("History"))
        }

        @Test func mastheadSetsTheTitleBesideTheOfficialStaticLogo() {
            let html = header()

            #expect(html.contains(#"<svg class="covane-logo" aria-hidden="true""#))
            #expect(html.contains(#"<h1 class="site-title">Kit</h1>"#))
            #expect(html.contains(##"<rect width="64" height="64" rx="10" fill="#193043" />"##))
            #expect(!html.contains("<animate"))
            #expect(!html.contains("<script"))
        }

        @Test func mastheadCarriesTheItalicSubtitleOnEveryTab() {
            for tab in [SiteHeader.Tab.coverage, .tests, .history] {
                #expect(
                    header(tab).contains(
                        #"<span class="subtitle">Test &amp; coverage report</span>"#))
            }
        }

        // 2026-12-17T04:26:53Z
        private let buildDate = Date(timeIntervalSince1970: 1_797_481_613)

        private func byline(
            commit: String? = "abc123456789", subject: String? = "Fix sorting", date: Date? = nil
        ) -> String {
            SiteHeader(
                title: "Kit", currentTab: .coverage, hasTestsPage: false, rootPath: "",
                run: ReportHeader(commit: commit, subject: subject, date: date)
            ).bylineHTML
        }

        @Test func bylineShowsTheShortCommitTheSubjectAndTheUTCTime() {
            let html = byline(date: buildDate).withCompactHTMLLayout

            #expect(html.contains(#"<span class="revision">abc1234</span>"#))
            #expect(html.contains(#"<span class="subject">Fix sorting</span>"#))
            #expect(
                html.contains(
                    #"<time class="stamp" datetime="2026-12-17T04:26:53Z">17 Dec 2026 · 04:26 UTC</time>"#
                ))
        }

        @Test func bylineEscapesTheSubject() {
            #expect(byline(subject: "Fix <b>&").contains("Fix &lt;b&gt;&amp;"))
        }

        @Test func bylineOmitsWhatIsNotAvailable() {
            let withoutTime = byline()
            let onlyTime = byline(commit: nil, subject: nil, date: buildDate)

            #expect(!withoutTime.contains("<time"))
            #expect(withoutTime.contains("revision") && withoutTime.contains("subject"))
            #expect(!onlyTime.contains("revision") && !onlyTime.contains("subject"))
            #expect(onlyTime.contains("<time"))
        }

        @Test func bylineIsLeftOutWithoutAnyRunDetails() {
            #expect(byline(commit: nil, subject: nil).isEmpty)
            #expect(byline(commit: "", subject: "  ").isEmpty)
        }
    }
}
