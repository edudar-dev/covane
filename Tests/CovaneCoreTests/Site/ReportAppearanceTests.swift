import Foundation
import Testing

@testable import CovaneCore

@Suite struct ReportAppearanceTests {
    @Test func defaultAppearanceKeepsTheEmbeddedStylesheet() throws {
        #expect(try ReportAppearance().stylesheet == SiteStylesheet.contents)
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

    @Test func malformedSettingsFail() {
        #expect(throws: (any Error).self) {
            try ReportAppearance(settings: Data("no JSON".utf8))
        }
    }
}
