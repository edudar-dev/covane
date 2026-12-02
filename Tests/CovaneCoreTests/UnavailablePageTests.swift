import Foundation
import Testing

@testable import CovaneCore

/// 2026-12-01T08:30:00Z
private let buildDate = Date(timeIntervalSince1970: 1_796_113_800)

private func page(
    reason: String = "Package tests failed", commit: String? = "abc1234",
    subject: String? = "Fix sorting", title: String = "Kit"
) -> String {
    UnavailablePage(title: title, reason: reason, commit: commit, subject: subject).html
}

@Test func thePageSaysCoverageIsNotAvailableAndGivesTheReason() {
    let html = page()

    #expect(html.contains("Coverage is not available for this commit."))
    #expect(html.contains("Package tests failed"))
}

@Test func thePageShowsTheProjectTheCommitAndTheSubject() {
    let html = page()

    #expect(html.contains("<title>Kit</title>"))
    #expect(html.contains(#"<h1 class="site-title">Kit</h1>"#))
    #expect(html.contains("abc1234"))
    #expect(html.contains("Fix sorting"))
}

@Test func thePageLeavesOutTheCommitAndSubjectWhenNotGiven() {
    let html = page(commit: nil, subject: nil)

    #expect(!html.contains("abc1234"))
    #expect(!html.contains("Fix sorting"))
}

@Test func thePageHasNoTabsAndLinksTheStylesheet() {
    let html = page()

    #expect(!html.contains(#"class="tabs""#))
    #expect(html.contains(#"<link rel="stylesheet" href="report.css">"#))
}

@Test func theReasonTheSubjectAndTheTitleAreEscaped() {
    let html = page(
        reason: "<script>alert(1)</script> & more", subject: "<b>x</b>", title: "<i>Kit</i>")

    #expect(!html.contains("<script"))
    #expect(html.contains("&lt;script&gt;alert(1)&lt;/script&gt; &amp; more"))
    #expect(html.contains("&lt;b&gt;x&lt;/b&gt;"))
    #expect(html.contains("&lt;i&gt;Kit&lt;/i&gt;"))
}

@Test func theSiteHoldsThePageTheTotalsAndTheStylesheet() throws {
    let site = try UnavailableSite(
        title: "Kit", reason: "Package tests failed", commit: "abc1234", subject: nil,
        date: buildDate)

    #expect(site.files.map(\.path) == ["index.html", "totals.json", "report.css"])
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
