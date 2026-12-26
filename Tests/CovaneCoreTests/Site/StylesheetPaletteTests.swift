import Foundation
import Testing

@testable import CovaneCore

extension Site {
    /// Byte-level contract for the CSS custom property palette tokens (D4, report-ui.md).
    /// Rendered layout, hover/selection appearance, spacing, and typography are verified in
    /// Playwright (`Tests/ReportBrowser`).
    @Suite struct StylesheetPaletteTests {
        private var css: String { SiteStylesheet.contents }

        /// The tokens a scheme replaces: the light values stand in `:root`, the dark ones
        /// in the `prefers-color-scheme` block.
        private var lightBrandTokens: [String: String] {
            [
                "--bg": "oklch(97.5% 0.010 var(--brand-hue))", "--surface": "oklch(100% 0 0)",
                "--code-bg": "oklch(99.5% 0.002 var(--brand-hue))",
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

        /// The body of the first rule whose selector is exactly `selector`.
        private func rule(_ selector: String) -> Substring? {
            guard let start = css.range(of: "\n\(selector) {")?.upperBound,
                let end = css[start...].firstIndex(of: "}")
            else { return nil }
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
            #expect(css.contains("--gutter: color-mix(in oklch, var(--fg) 5%, var(--bg));"))
            #expect(css.contains("--code-fg: var(--fg);"))
        }

        @Test func tierColoursKeepTheirOwnValuesInBothThemes() throws {
            #expect(css.contains("--hit: #167354; --partial: #905611; --miss: #ad4137;"))
            #expect(
                try darkBlock().contains("--hit: #73cfaa; --partial: #eabb67; --miss: #ff9b8c;"))
        }

        @Test func coverageMarksUseSeparateColoursFromPercentageText() throws {
            #expect(css.contains("--hit-mark: #29946c;"))
            #expect(try darkBlock().contains("--hit-mark: #6cd2a5;"))
            #expect(css.contains(".key.high, .fill.high { background: var(--hit-mark); }"))
            #expect(
                css.contains(".source tr.covered td.count { border-right-color: var(--hit-mark); }")
            )
            #expect(css.contains(".percent.high { color: var(--hit); }"))
        }

        @Test func seriesColoursHaveTheirOwnValuesInBothThemes() throws {
            #expect(
                css.contains(
                    "--series-lines: #6a4fc0; --series-regions: #c84b9b; --series-branches: #088298;"
                ))
            #expect(
                try darkBlock().contains(
                    "--series-lines: #8f7ae6; --series-regions: #e06aae; --series-branches: #3dd2f1;"
                ))
            #expect(css.contains("--series-conditions: var(--fg);"))
        }

        @Test func changeColoursFollowTheHighAndLowTiersUnlessSet() {
            #expect(css.contains("--increase: var(--hit);"))
            #expect(css.contains("--decrease: var(--miss);"))
            #expect(css.contains(".change.up { color: var(--increase); }"))
            #expect(css.contains(".change.down { color: var(--decrease); }"))
        }

        @Test(arguments: ["lines", "regions", "branches", "conditions"])
        func aSeriesIsDrawnAndKeyedInItsOwnColour(series: String) throws {
            let colour = "var(--series-\(series))"
            let drawn = try #require(rule(".trend-\(series)"))
            #expect(drawn.contains("stroke: \(colour); fill: \(colour);"))
            #expect(css.contains(".trend-\(series)-swatch { --series-color: \(colour); }"))
        }

        @Test(arguments: ["lines", "regions"])
        func aSparklineShadesInItsSeriesColour(series: String) throws {
            let drawn = try #require(rule(".trend-\(series)"))
            #expect(drawn.contains("stop-color: var(--series-\(series));"))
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
    }
}
