import Testing

@testable import CovaneCore

extension Site {
    @Suite struct IndexPageLayoutTests {
        private let html = IndexPage(
            title: "Coverage", files: sampleFiles, tests: nil, commit: nil,
            baselineNotice: "No baseline."
        ).html.withCompactHTMLLayout

        @Test func theSummarySitsInARailBesideTheFiles() {
            #expect(html.contains(#"<div class="rail"><section class="metrics""#))
            #expect(
                html.contains(#"</section></div><div class="rail-body"><section class="files""#))
        }

        @Test func theBaselineNoticeStaysAboveBothColumns() {
            #expect(html.contains(#"No baseline.</p><div class="with-rail">"#))
        }
    }
}
