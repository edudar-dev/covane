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

        @Test func aLineEndNameCarriesASwatchFilledWithItsSeriesColour() throws {
            let swatch = try #require(rule(".trend-end .swatch"))
            #expect(swatch.contains("background: var(--series-color);"))
        }

        @Test func lineEndNamesAreSpacedByTheHeightTheyAreSet() {
            let lineHeight = Int(SeriesEndLabels.lineHeight)
            #expect(css.contains("font: 11px/\(lineHeight)px var(--sans);"))
        }

        @Test func lineEndRoomMatchesTheStylesheet() {
            let room = Int(SeriesEndLabels.labelRoom)
            #expect(css.contains("--end-label-room: \(room)px;"))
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
            #expect(css.contains("font: 12.5px/1.75 var(--mono);"))
        }
    }
}
