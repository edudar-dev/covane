import Testing

@testable import CovaneCore

extension Site {
    @Suite struct SourceStylesheetTests {
        private var css: String { SiteStylesheet.contents }

        /// The declarations of the rule whose selector stands alone at the start of a line.
        private func declarations(of selector: String) throws -> Substring {
            let start = try #require(css.range(of: "\n\(selector) {")).upperBound
            let end = try #require(css.range(of: "}", range: start..<css.endIndex)).lowerBound
            return css[start..<end]
        }

        // The coverage index styles `.count` as a flex box, which would collapse an empty
        // hit cell and let the code scroll through the pinned column.
        @Test func hitCellsKeepTheTableCellLayout() throws {
            #expect(try declarations(of: ".source td.count").contains("display: table-cell;"))
        }

        // Browsers give `<code>` their own monospace face and size.
        @Test func codeInheritsTheEditorTypography() {
            #expect(css.contains(".source code { font: inherit; }"))
        }

        @Test func thePathAndCodeShrinkOnlyAtThePrototypesPhoneWidth() {
            #expect(
                css.contains(
                    """
                    @media (max-width: 570px) {
                      .file-heading .path { font-size: 13px; }
                      .source { font-size: 11px; }
                    }
                    """))
        }
    }
}
