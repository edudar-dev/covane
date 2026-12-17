import Foundation
import Testing

@testable import CovaneCore

extension Site {
    @Suite struct StylesheetPaletteTests {
        private static let slateBlueHue = "245"

        private var css: String { SiteStylesheet.contents }

        /// The tokens a scheme replaces: the light values stand in `:root`, the dark ones
        /// in the `prefers-color-scheme` block.
        private var lightBrandTokens: [String: String] {
            [
                "--bg": "oklch(97.5% 0.010 245)", "--surface": "oklch(100% 0 0)",
                "--code-bg": "oklch(94% 0.014 245)", "--fg": "oklch(22% 0.020 245)",
                "--accent": "oklch(45% 0.115 245)",
            ]
        }

        private var darkBrandTokens: [String: String] {
            [
                "--bg": "oklch(15% 0.014 245)", "--surface": "oklch(20% 0.016 245)",
                "--code-bg": "oklch(12% 0.012 245)", "--fg": "oklch(93% 0.010 245)",
                "--accent": "oklch(76% 0.095 245)",
            ]
        }

        private var darkBlock: Substring {
            let start = css.range(of: "@media (prefers-color-scheme: dark)")!.upperBound
            let end = css.range(of: "\n}\n", range: start..<css.endIndex)!.lowerBound
            return css[start..<end]
        }

        @Test func lightBrandColoursAreSlateBlueOKLCH() {
            for (token, value) in lightBrandTokens {
                #expect(css.contains("\(token): \(value);"), "\(token) should be \(value)")
            }
        }

        @Test func darkBrandColoursAreSlateBlueOKLCH() {
            for (token, value) in darkBrandTokens {
                #expect(darkBlock.contains("\(token): \(value);"), "\(token) should be \(value)")
            }
        }

        @Test func everyBrandColourSharesTheSlateBlueHue() {
            let brand = Array(lightBrandTokens.values) + Array(darkBrandTokens.values)
            for value in brand where !value.contains("100% 0 0") {
                #expect(value.hasSuffix("\(Self.slateBlueHue))"), "\(value) leaves the hue")
            }
        }

        @Test func mutedTextRulesSelectionGutterAndHighlightFollowTheBrandColours() {
            for token in [
                "--muted", "--line", "--rule", "--selection", "--gutter", "--highlight",
            ] {
                #expect(
                    css.contains("\(token): color-mix(in oklch,"),
                    "\(token) should be mixed from the brand colours")
            }
        }

        @Test func codeTextIsPairedWithItsBackgroundOnSourcePages() {
            #expect(css.contains("--code-fg: var(--fg);"))
            #expect(css.contains("background: var(--code-bg); color: var(--code-fg);"))
        }

        @Test func tierColoursKeepTheirOwnValuesInBothThemes() {
            #expect(css.contains("--hit: #257a39; --partial: #946010; --miss: #c2362f;"))
            #expect(darkBlock.contains("--hit: #5cbf72; --partial: #e0a84a; --miss: #ef6b63;"))
        }

        @Test func colourValuesAreWrittenOnlyInTheTokensSection() throws {
            let afterTokens = try #require(css.range(of: "* { box-sizing"))
            let rest = css[afterTokens.lowerBound...]

            #expect(rest.range(of: #"#[0-9a-fA-F]{3,8}\b"#, options: .regularExpression) == nil)
            for notation in ["oklch(", "rgb(", "hsl("] {
                #expect(!rest.contains(notation), "\(notation) belongs in the tokens section")
            }
        }

        @Test func tableRowsAndTestListsPadSixPixelsVertically() {
            #expect(css.contains("--row-padding: 6px;"))
            #expect(css.contains("padding: var(--row-padding) 16px;"))
        }

        @Test func coarsePointersGetTouchTargetsOfTheTokenSize() {
            #expect(css.contains("--touch-target: 44px;"))
            #expect(css.contains("@media (pointer: coarse)"))
            #expect(css.contains("min-height: var(--touch-target);"))
        }

        @Test func headingsUseTheSerifAndCodeTheMonospaceFace() {
            #expect(css.contains("h1, h2, h3 { font-family: var(--serif); }"))
            #expect(css.contains("font: 12.5px/1.6 var(--mono);"))
        }
    }
}
