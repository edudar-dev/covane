import Testing

@testable import CovaneCore

extension Site {
    /// Byte-level contract confirming the shipped stylesheet matches the embedded asset.
    @Suite struct EmbeddedWebAssetsTests {
        @Test func siteStylesheetMatchesEmbeddedStylesheet() {
            let css = EmbeddedWebAssets.stylesheet
            #expect(!css.isEmpty)
            #expect(css.hasSuffix("}"))
            #expect(SiteStylesheet.contents == css)
        }
    }
}
