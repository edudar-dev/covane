import Foundation
import Testing

@testable import CovaneCore

extension Site {
    @Suite struct NotLatestNoticeTests {
        private let sampleFile = FileTotals(
            relativePath: "Core/Model.swift",
            lines: LineSummary(count: 10, covered: 9))
        private let expectedContainer =
            #"<p class="not-latest-notice" role="status" data-latest-url="../latest.json" data-history-url="../index.html" hidden></p>"#

        @Test func publishedIndexPageIncludesNoticeContainerAndScript() {
            let html = IndexPage(
                title: "Kit", files: [sampleFile], tests: nil, commit: "1111111",
                historyPath: "../index.html"
            ).html

            #expect(html.contains(expectedContainer))
            #expect(html.contains(EmbeddedWebAssets.Scripts.notLatestNotice))
        }

        @Test func standaloneIndexPageOmitsNoticeContainerAndScript() {
            let html = IndexPage(
                title: "Kit", files: [sampleFile], tests: nil, commit: "1111111", historyPath: nil
            ).html

            #expect(!html.contains("not-latest-notice"))
            #expect(!html.contains("data-latest-url"))
        }

        @Test func publishedTestsPageIncludesNoticeContainerAndScript() {
            let results = TestResults(cases: [
                TestResults.TestCase(
                    suite: "Suite", name: "testOne", seconds: 0.1, outcome: .passed)
            ])
            let html = TestsPage(
                title: "Kit", results: results,
                run: ReportHeader(commit: "1111111", historyPath: "../index.html")
            ).html

            #expect(html.contains(expectedContainer))
            #expect(html.contains(EmbeddedWebAssets.Scripts.notLatestNotice))
        }

        @Test func standaloneTestsPageOmitsNoticeContainerAndScript() {
            let results = TestResults(cases: [
                TestResults.TestCase(
                    suite: "Suite", name: "testOne", seconds: 0.1, outcome: .passed)
            ])
            let html = TestsPage(
                title: "Kit", results: results,
                run: ReportHeader(commit: "1111111", historyPath: nil)
            ).html

            #expect(!html.contains("not-latest-notice"))
            #expect(!html.contains("data-latest-url"))
        }
    }
}
