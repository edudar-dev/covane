import Foundation
import Testing

@testable import CovaneCore

extension Site {
    @Suite struct StylesheetPaletteTests {
        private var css: String { SiteStylesheet.contents }

        /// The tokens a scheme replaces: the light values stand in `:root`, the dark ones
        /// in the `prefers-color-scheme` block.
        private var lightBrandTokens: [String: String] {
            [
                "--bg": "oklch(97.5% 0.010 var(--brand-hue))", "--surface": "oklch(100% 0 0)",
                "--code-bg": "oklch(94% 0.014 var(--brand-hue))",
                "--fg": "oklch(22% 0.020 var(--brand-hue))",
                "--accent": "oklch(45% 0.115 var(--brand-hue))",
            ]
        }

        private var darkBrandTokens: [String: String] {
            [
                "--bg": "oklch(15% 0.014 var(--brand-hue))",
                "--surface": "oklch(20% 0.016 var(--brand-hue))",
                "--code-bg": "oklch(12% 0.012 var(--brand-hue))",
                "--fg": "oklch(93% 0.010 var(--brand-hue))",
                "--accent": "oklch(76% 0.095 var(--brand-hue))",
            ]
        }

        private func darkBlock() throws -> Substring {
            let start = try #require(css.range(of: "@media (prefers-color-scheme: dark)"))
                .upperBound
            let end = try #require(css.range(of: "\n}\n", range: start..<css.endIndex)).lowerBound
            return css[start..<end]
        }

        @Test func lightBrandColoursAreSlateBlueOKLCH() {
            #expect(css.contains("--brand-hue: 245;"))
            for (token, value) in lightBrandTokens {
                #expect(css.contains("\(token): \(value);"), "\(token) should be \(value)")
            }
        }

        @Test func darkBrandColoursAreSlateBlueOKLCH() throws {
            let darkBlock = try darkBlock()
            for (token, value) in darkBrandTokens {
                #expect(darkBlock.contains("\(token): \(value);"), "\(token) should be \(value)")
            }
        }

        @Test func mutedTextRulesSelectionGutterAndHighlightFollowTheBrandColours() {
            for token in [
                "--muted", "--line", "--rule", "--selection", "--neutral", "--gutter",
                "--highlight",
            ] {
                #expect(
                    css.contains("\(token): color-mix(in oklch,"),
                    "\(token) should be mixed from the brand colours")
            }
        }

        @Test func codeTextIsPairedWithItsBackgroundOnSourcePages() {
            #expect(css.contains("--gutter: color-mix(in oklch, var(--fg) 8%, var(--code-bg));"))
            #expect(css.contains("--code-fg: var(--fg);"))
            #expect(css.contains("background-color: var(--code-bg); color: var(--code-fg);"))
        }

        @Test func aMissedLineKeepsItsTintWhenHoveredOrSelected() {
            #expect(css.contains(".source tr.missed td.code { background-image:"))
            #expect(css.contains(".source tr:hover td.code { background-color:"))
            #expect(css.contains(".source tr:target td.code { background-color:"))
            #expect(!css.contains(".source tr:target td {"))
        }

        @Test func neverRunRegionsAndSelectedTextStayTranslucentOverEveryBackground() {
            #expect(
                css.contains("--unrun-tint: color-mix(in oklab, var(--miss) 24%, transparent);"))
            #expect(css.contains(".source ::selection { background: var(--source-selection); }"))
        }

        @Test func tierColoursKeepTheirOwnValuesInBothThemes() throws {
            #expect(css.contains("--hit: #167354; --partial: #905611; --miss: #ad4137;"))
            #expect(
                try darkBlock().contains("--hit: #73cfaa; --partial: #eabb67; --miss: #ff9b8c;"))
        }

        @Test func coverageMarksUseSeparateColoursFromPercentageText() throws {
            #expect(css.contains("--line-mark: #29946c;"))
            #expect(css.contains("--region-mark: #3972ac;"))
            #expect(try darkBlock().contains("--line-mark: #6cd2a5;"))
            #expect(try darkBlock().contains("--region-mark: #85b8f1;"))
            #expect(css.contains(".key.high, .fill.high { background: var(--line-mark); }"))
            #expect(css.contains(".percent.high { color: var(--hit); }"))
        }

        @Test func branchSeriesUsesHighContrastAmberForLineAndLegend() {
            #expect(
                css.contains(".trend-branches { stroke: var(--partial); fill: var(--partial); }"))
            #expect(css.contains(".trend-branches-swatch { --series-color: var(--partial); }"))
        }

        @Test func historySeriesCheckboxUsesAThemeAppropriateCheckMark() throws {
            #expect(css.contains("--series-check: #fff;"))
            #expect(try darkBlock().contains("--series-check: #111;"))
            #expect(css.contains("border: solid var(--series-check);"))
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
            #expect(css.contains("padding: var(--row-padding) var(--row-inset);"))
        }

        @Test func coarsePointersGetTouchTargetsOfTheTokenSize() {
            #expect(css.contains("--touch-target: 44px;"))
            #expect(css.contains("@media (pointer: coarse)"))
            #expect(css.contains("min-height: var(--touch-target);"))
            #expect(css.contains("padding-block: calc((var(--touch-target) - 1lh) / 2);"))
        }

        @Test func serifFiguresUseExplicitFacesAndLiningTabularNumerals() {
            #expect(css.contains(#"--serif: Georgia, "Times New Roman", serif;"#))
            for selector in [".metric .value", ".test-figure"] {
                let rule = css.components(separatedBy: "\(selector) {").dropFirst().first?
                    .components(separatedBy: "}").first
                #expect(rule?.contains("font-variant-numeric: lining-nums tabular-nums;") == true)
            }
        }

        @Test func headingsUseTheSerifAndCodeTheMonospaceFace() {
            #expect(css.contains("h1, h2, h3 { font-family: var(--serif); }"))
            #expect(css.contains("font: 12.5px/1.6 var(--mono);"))
        }
    }
}
