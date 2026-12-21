import Foundation
import Testing

@testable import CovaneCore

@Suite struct ReportAppearanceTests {
    @Test func defaultAppearanceKeepsTheEmbeddedStylesheet() throws {
        #expect(try ReportAppearance().stylesheet == SiteStylesheet.contents)
        #expect(try ReportAppearance().thresholds.high == 90)
        #expect(try ReportAppearance().thresholds.medium == 75)
    }

    @Test func customThresholdsUseExactBoundaries() throws {
        let appearance = try ReportAppearance(
            settings: Data(
                #"{"coverageThresholds":{"high":80,"medium":60}}"#.utf8))
        let thresholds = appearance.thresholds
        #expect(thresholds.high == 80)
        #expect(thresholds.medium == 60)
        #expect(CoverageTier(covered: 80, total: 100, thresholds: thresholds) == .high)
        #expect(CoverageTier(covered: 79, total: 100, thresholds: thresholds) == .medium)
        #expect(CoverageTier(covered: 60, total: 100, thresholds: thresholds) == .medium)
        #expect(CoverageTier(covered: 59, total: 100, thresholds: thresholds) == .low)
        #expect(CoverageTier(percent: 80, thresholds: thresholds) == .high)
        #expect(CoverageTier(percent: 60, thresholds: thresholds) == .medium)
        #expect(CoverageTier(covered: 0, total: 0, thresholds: thresholds) == .high)
    }

    @Test(arguments: [(101, 75), (90, -1), (70, 75), (75, 75)])
    func invalidThresholdsAreRejected(pair: (Int, Int)) {
        let settings = Data(
            #"{"coverageThresholds":{"high":\#(pair.0),"medium":\#(pair.1)}}"#.utf8)
        #expect(throws: CoverageThresholds.InvalidThresholds.self) {
            try ReportAppearance(settings: settings)
        }
    }

    @Test func missingThresholdUsesItsDefault() throws {
        let appearance = try ReportAppearance(
            settings: Data(
                #"{"coverageThresholds":{"medium":60}}"#.utf8))
        #expect(appearance.thresholds.high == 90)
        #expect(appearance.thresholds.medium == 60)
    }

    @Test(arguments: ["80.5", "true", "\"80\""])
    func malformedThresholdValuesAreRejected(value: String) {
        let settings = Data(#"{"coverageThresholds":{"high":\#(value)}}"#.utf8)
        #expect(throws: CoverageThresholds.InvalidThresholds.self) {
            try ReportAppearance(settings: settings)
        }
    }

    @Test func hueChangesBothThemesAndPreservesSemanticColours() throws {
        let appearance = try ReportAppearance(overrides: ["hue": "320"])
        #expect(appearance.stylesheet.contains("--brand-hue: 320;"))
        #expect(appearance.stylesheet.contains("oklch(15% 0.014 var(--brand-hue))"))
        #expect(appearance.stylesheet.contains("--hit: #167354"))
        #expect(appearance.stylesheet.contains("--hit: #73cfaa"))
    }

    @Test func settingsAndOverridesMergeByColour() throws {
        let settings = Data(
            """
            {"hue": 320, "light": {"page": "#fffafa", "link": "#651a60"}, "dark": {"page": "#181018"}}
            """.utf8)
        let appearance = try ReportAppearance(
            settings: settings, overrides: ["light-page": "#ffffff"])
        #expect(appearance.stylesheet.contains("--bg: #ffffff"))
        #expect(appearance.stylesheet.contains("--accent: #651a60"))
        #expect(appearance.stylesheet.contains("--bg: #181018"))
        #expect(!appearance.stylesheet.contains("#fffafa"))
    }

    @Test(arguments: ["-1", "360", "NaN", "hello"])
    func invalidHueIsRejected(value: String) {
        #expect(throws: (any Error).self) {
            try ReportAppearance(overrides: ["hue": value])
        }
    }

    @Test(arguments: ["red;}", "#00", "#ffffff", "url(https://example.com)"])
    func invalidOrUnreadableLightTextIsRejected(value: String) {
        #expect(throws: (any Error).self) {
            try ReportAppearance(overrides: ["light-text": value])
        }
    }

    @Test func boundaryPaletteDerivesReadablyTintedHoverTargetAndSelection() throws {
        let appearance = try ReportAppearance(overrides: [
            "light-page": "#f4f4f4", "light-code": "#f4f4f4", "light-text": "#383838",
            "light-link": "#000000", "dark-page": "#282828", "dark-code": "#282828",
            "dark-text": "#e0e0e0", "dark-link": "#ffffff",
        ])
        for declaration in [
            "--selection: color-mix(in oklab, var(--accent) 6%, var(--bg));",
            "--code-target: color-mix(in oklab, var(--accent) 6%, var(--code-bg));",
            "--source-selection: color-mix(in oklab, var(--accent) 5%, transparent);",
        ] {
            #expect(appearance.stylesheet.components(separatedBy: declaration).count == 3)
        }
    }

    @Test func lowContrastTextIsRejectedEvenWhenItContrastsWithThePage() {
        #expect(throws: (any Error).self) {
            try ReportAppearance(overrides: [
                "light-page": "#f4f4f4", "light-code": "#f4f4f4",
                "light-text": "#595959", "light-link": "#000000",
            ])
        }
    }

    @Test func malformedSettingsFail() {
        #expect(throws: (any Error).self) {
            try ReportAppearance(settings: Data("no JSON".utf8))
        }
    }
}
