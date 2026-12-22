import Testing

@testable import CovaneCore

extension Site {
    @Suite struct TestsPageLayoutTests {
        private func html(_ cases: [TestResults.TestCase]) -> String {
            TestsPage(title: "Coverage", results: TestResults(cases: cases)).html
                .withCompactHTMLLayout
        }

        private let passing = TestResults.TestCase(
            suite: "PathTests", name: "joins()", seconds: nil, outcome: .passed)

        @Test func theSummarySitsInARailBesideTheSuites() {
            let page = html([passing])

            #expect(page.contains(#"<div class="with-rail"><div class="test-cards rail">"#))
            #expect(
                page.contains(#"</div><div class="rail-body"><div class="test-suites-head">"#))
        }

        @Test func anEmptyRunHasNoSecondColumn() {
            let page = html([])

            #expect(page.contains(#"<div class="test-cards">"#))
            #expect(!page.contains("rail"))
        }
    }
}
