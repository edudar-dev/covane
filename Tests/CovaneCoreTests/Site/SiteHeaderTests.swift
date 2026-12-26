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

        @Test func headerShowsShortCommitAndEscapedSubject() {
            let html = SiteHeader(
                title: "Kit", currentTab: .coverage, hasTestsPage: false, rootPath: "",
                run: ReportHeader(commit: "abc123456789", subject: "Fix <sorting> & filtering")
            ).bylineHTML
            #expect(html.contains("abc1234"))
            #expect(html.contains("Fix &lt;sorting&gt; &amp; filtering"))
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

        @Test func mastheadSetsTheTitleBesideTheOfficialStaticLogo() {
            let html = header()

            #expect(html.contains(#"<svg class="covane-logo" aria-hidden="true""#))
            #expect(html.contains(#"<h1 class="site-title">Kit</h1>"#))
            #expect(html.contains(##"<rect width="64" height="64" rx="10" fill="#193043" />"##))
            #expect(!html.contains("<animate"))
            #expect(!html.contains("<script"))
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
