import Testing

@testable import CovaneCore

extension Site {
    @Suite struct PageWidthStylesheetTests {
        private var css: String { SiteStylesheet.contents }

        // A page with its own limit would move the masthead as a reader changes tabs.
        @Test func everyPageSharesOneWidthLimit() {
            #expect(css.contains("\n.page { max-width: var(--page-width);"))
            #expect(!css.contains(".page { max-width: none"))
        }
    }
}
