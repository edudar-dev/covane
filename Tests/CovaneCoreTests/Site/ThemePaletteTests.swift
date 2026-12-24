import Foundation
import Testing

@testable import CovaneCore

@Suite struct ThemePaletteTests {
    /// The stylesheet's own colours, which a project may repeat without being warned.
    private static let lightDefaults = [
        "high": "#167354", "partial": "#905611", "low": "#ad4137", "increase": "#167354",
        "decrease": "#ad4137", "lines": "#6a4fc0", "regions": "#c84b9b", "branches": "#088298",
    ]
    private static let darkDefaults = [
        "high": "#73cfaa", "partial": "#eabb67", "low": "#ff9b8c", "increase": "#73cfaa",
        "decrease": "#ff9b8c", "lines": "#8f7ae6", "regions": "#e06aae", "branches": "#3dd2f1",
    ]

    private func warnings(_ overrides: [String: String]) throws -> [String] {
        try ReportAppearance(overrides: overrides).warnings
    }

    @Test(arguments: [("light", lightDefaults), ("dark", darkDefaults)])
    func choosingTheDefaultColoursWarnsOfNothing(
        theme: String, colours: [String: String]
    )
        throws
    {
        let overrides = Dictionary(
            uniqueKeysWithValues: colours.map { ("\(theme)-\($0.key)", $0.value) })
        #expect(try warnings(overrides).isEmpty)
    }

    @Test(arguments: ["light", "dark"])
    func theColoursMeasuredAgainstAreTheStylesheets(theme: String) throws {
        let css = SiteStylesheet.contents
        let dark = try #require(css.range(of: "@media (prefers-color-scheme: dark)"))
        let block = theme == "light" ? css[..<dark.lowerBound] : css[dark.upperBound...]
        for (role, value) in ThemePalette.defaults(for: theme) {
            let token = ["high": "hit", "low": "miss", "partial": "partial"][role]
            #expect(block.contains("--\(token ?? "series-\(role)"): \(value);"))
        }
        let brandTokens = ["page": "bg", "link": "accent", "text": "fg"]
        for (role, colour) in ThemePalette.brandDefaults(for: theme) {
            let value = String(
                format: "oklch(%g%% %.3f var(--brand-hue))", colour.lightness * 100, colour.chroma)
            #expect(block.contains("--\(try #require(brandTokens[role])): \(value);"))
        }
        #expect(css.contains("--brand-hue: \(Int(ThemePalette.defaultHue));"))
    }

    /// Grey of about 3.5:1 on the light page: enough for a line, not for a number.
    @Test(arguments: ["high", "partial", "low", "increase", "decrease"])
    func aColourOfNumbersNeedsTextContrast(role: String) throws {
        #expect(
            try warnings(["light-\(role)": "#808080"]).contains(
                "light-\(role) is too faint on the page: 3.6:1, below 4.5:1."))
    }

    @Test(arguments: ["lines", "regions", "branches", "conditions"])
    func aSeriesColourNeedsOnlyTheContrastOfAShape(role: String) throws {
        #expect(try !warnings(["light-\(role)": "#808080"]).contains { $0.contains("faint") })
        #expect(
            try warnings(["light-\(role)": "#b0b0b0"]).contains(
                "light-\(role) is too faint on the page: 2.0:1, below 3.0:1."))
    }

    @Test(arguments: [
        (["light-low": "#167354"], "light-high and light-low"),
        (["light-increase": "#ad4137"], "light-increase and light-decrease"),
        (["light-lines": "#c84b9b", "light-regions": "#c84b9b"], "light-lines and light-regions"),
        (["light-branches": "#167354"], "light-high and light-branches"),
        (["light-link": "#651a60", "light-regions": "#651a60"], "light-link and light-regions"),
        (["dark-partial": "#ff9b8c"], "dark-partial and dark-low"),
    ])
    func coloursThatMeanDifferentThingsMustDiffer(
        overrides: [String: String], pair: String
    ) throws {
        #expect(try warnings(overrides) == ["\(pair) are too alike to tell apart."])
    }

    /// The unset series move away from the colour taken, rather than clash with it.
    @Test func aSeriesColourTakingAnUnsetSeriesDefaultWarnsOfNothing() throws {
        #expect(try warnings(["light-lines": "#c84b9b"]).isEmpty)
    }

    @Test func aChangeColourFollowingATierIsComparedAsThatTier() throws {
        #expect(
            try warnings(["light-high": "#1d4ed8", "light-decrease": "#1d4ed8"]).contains(
                "light-increase and light-decrease are too alike to tell apart."))
    }

    @Test func aBrandColourAloneWarnsOfNothing() throws {
        #expect(try warnings(["dark-link": "#73cfaa"]).isEmpty)
    }

    @Test func faintnessIsMeasuredAgainstTheChosenPage() throws {
        let barelyReadable = ["light-high": "#717171"]
        #expect(try !warnings(barelyReadable).contains { $0.contains("faint") })
        let onGreyerPage = barelyReadable.merging(["light-page": "#f4f4f4"]) { first, _ in first }
        #expect(try warnings(onGreyerPage).contains { $0.contains("faint") })
    }

    @Test func aReportWithWarningsIsStillBuiltInTheChosenColours() throws {
        let appearance = try ReportAppearance(overrides: ["light-high": "#ffffff"])
        #expect(!appearance.warnings.isEmpty)
        #expect(appearance.stylesheet.contains("--hit: #ffffff;"))
    }
}
