import Foundation
import Testing

@testable import CovaneCore

/// 2026-12-01T08:30:00Z
private let newestDate = Date(timeIntervalSince1970: 1_796_113_800)
private let secondsPerDay = 86_400.0

private func run(
    _ folder: String, daysAgo: Double = 0, covered: Int = 9, subject: String? = nil
) -> HistoryRun {
    let totals = RunTotals(
        commit: folder, subject: subject, date: newestDate - daysAgo * secondsPerDay, tests: nil,
        files: [
            FileTotals(
                relativePath: "Core/Model.swift", lines: LineSummary(count: 10, covered: covered))
        ])
    return HistoryRun(folder: folder, totals: totals)
}

private func page(_ runs: [HistoryRun], title: String = "Kit") throws -> String {
    try HistoryPage(title: title, runs: runs).html
}

private let threeRuns = [
    run("1111111", daysAgo: 2), run("3333333", daysAgo: 0), run("2222222", daysAgo: 1),
]

@Test func thePageRedirectsToTheNewestRunsReportWithoutScript() throws {
    let html = try page(threeRuns)

    #expect(html.contains(#"<meta http-equiv="refresh" content="0; url=3333333/index.html">"#))
    #expect(!html.contains("<script"))
}

@Test func theListHoldsEveryRunNewestFirst() throws {
    let html = try page(threeRuns)

    let hrefs = html.matches(of: /href="(\d{7})\/index\.html"/).map { String($0.output.1) }
    #expect(hrefs == ["3333333", "2222222", "1111111"])
}

@Test func runsBuiltAtTheSameTimeAreOrderedByFolder() throws {
    let html = try page([run("bbbbbbb"), run("aaaaaaa")])

    #expect(html.contains("url=aaaaaaa/index.html"))
}

@Test func aRowShowsTheDateTheLineCoverageAndTheSubject() throws {
    let html = try page([run("abc1234", covered: 9, subject: "Fix <b>sorting</b> & more")])

    #expect(html.contains(#"<time datetime="2026-12-01T08:30:00Z">2026-12-01 08:30 UTC</time>"#))
    #expect(html.contains(#"<span class="percent high">90.0%</span>"#))
    #expect(html.contains("Fix &lt;b&gt;sorting&lt;/b&gt; &amp; more"))
}

@Test func aRunWithoutASubjectStillListsItsOtherColumns() throws {
    let html = try page([run("abc1234", subject: nil)])

    #expect(html.contains(#"<td class="subject"></td>"#))
}

@Test func thePageUsesTheSiteStylesheetAndTheProjectHeadingButNoTabs() throws {
    let html = try page(threeRuns, title: "Kit & Tools")

    #expect(html.contains(#"<link rel="stylesheet" href="report.css">"#))
    #expect(html.contains(#"<h1 class="site-title">Kit &amp; Tools</h1>"#))
    #expect(html.contains("<title>History · Kit &amp; Tools</title>"))
    #expect(!html.contains(#"class="tabs""#))
}

@Test func aFolderNameIsEncodedInTheLink() throws {
    let html = try page([run("pr 7#a")])

    #expect(html.contains(#"href="pr%207%23a/index.html""#))
}

@Test func noRunsIsAnError() {
    #expect(throws: HistoryPageError.noRuns) {
        try HistoryPage(title: "Kit", runs: [])
    }
}

@Test func aRunWithoutCoverageShowsItsReasonEscapedInPlaceOfTheLineCoverage() throws {
    let unavailable = HistoryRun(
        folder: "abc1234",
        totals: RunTotals(
            unavailableBecause: "<b>Tests</b> failed", commit: "abc1234", subject: nil,
            date: newestDate))

    let html = try page([unavailable])

    #expect(html.contains(#"<td class="lines"><span class="unavailable">"#))
    #expect(html.contains("&lt;b&gt;Tests&lt;/b&gt; failed"))
    #expect(!html.contains("%</span>"))
    #expect(html.contains(#"href="abc1234/index.html""#))
}

@Test func theRedirectGoesToTheNewestRunEvenWithoutCoverage() throws {
    let unavailable = HistoryRun(
        folder: "9999999",
        totals: RunTotals(
            unavailableBecause: "Tests failed", commit: "9999999", subject: nil,
            date: newestDate + secondsPerDay))

    let html = try page(threeRuns + [unavailable])

    #expect(html.contains("url=9999999/index.html"))
}
