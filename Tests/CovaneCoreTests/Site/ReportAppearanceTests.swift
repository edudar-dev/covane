import Foundation
import Testing

@testable import CovaneCore

@Suite struct ReportAppearanceTests {
    private static let chosen = "#123456"

    /// The custom properties each role a project may set replaces.
    private static let reportRoles: [(role: String, tokens: [String])] = [
        ("high", ["hit", "hit-mark"]), ("partial", ["partial", "partial-mark"]),
        ("low", ["miss", "miss-mark"]), ("increase", ["increase"]), ("decrease", ["decrease"]),
        ("lines", ["series-lines"]), ("regions", ["series-regions"]),
        ("branches", ["series-branches"]), ("conditions", ["series-conditions"]),
    ]

    /// What the appearance appends to the report's stylesheet.
    private func additions(_ appearance: ReportAppearance) -> String {
        String(appearance.stylesheet.dropFirst(SiteStylesheet.contents.count))
    }

    @Test(arguments: ["light", "dark"], reportRoles)
    func aReportRoleReplacesItsColoursInItsThemeOnly(
        theme: String, entry: (role: String, tokens: [String])
    ) throws {
        let appearance = try ReportAppearance(overrides: ["\(theme)-\(entry.role)": Self.chosen])
        let declarations = entry.tokens.map { "  --\($0): \(Self.chosen);\n" }.joined()
        let added = additions(appearance)
        // Series colours chosen to suit the change may follow.
        #expect(added.contains("(prefers-color-scheme: \(theme)) {\n  :root {\n\(declarations)"))
        #expect(added.components(separatedBy: "@media").count == 2)
    }

    @Test(arguments: ["light", "dark"], reportRoles.map(\.role))
    func anOptionWinsOverTheSettingsFileForAReportRole(theme: String, role: String) throws {
        let settings = Data(##"{"\##(theme)":{"\##(role)":"#654321"}}"##.utf8)
        let fromFile = try ReportAppearance(settings: settings)
        #expect(additions(fromFile).contains("#654321"))
        let overridden = try ReportAppearance(
            settings: settings, overrides: ["\(theme)-\(role)": Self.chosen])
        #expect(additions(overridden).contains(Self.chosen))
        #expect(!additions(overridden).contains("#654321"))
    }

    @Test(
        arguments: ["light", "dark"].flatMap { theme in
            reportRoles.map { "\(theme)-\($0.role)" }
        })
    func aMalformedReportColourIsRejected(key: String) throws {
        #expect(throws: AppearanceError.self) {
            try ReportAppearance(overrides: [key: "red;}"])
        }
        #expect(throws: AppearanceError.self) {
            try ReportAppearance.validateOptions([key: "#00"])
        }
        let parts = key.split(separator: "-")
        let settings = Data(#"{"\#(parts[0])":{"\#(parts[1])":"url(x)"}}"#.utf8)
        #expect(throws: AppearanceError.self) {
            try ReportAppearance(settings: settings)
        }
    }

    @Test(arguments: ["light", "dark"])
    func anUnknownRoleInTheSettingsFileNamesTheKeyAndValidRoles(theme: String) {
        let settings = Data(##"{"\##(theme)":{"medium":"#123456"}}"##.utf8)
        let error = #expect(throws: AppearanceError.self) {
            try ReportAppearance(settings: settings)
        }
        #expect(error == .unknownRole("\(theme)-medium"))
        let message = error?.description ?? ""
        #expect(message.contains("\(theme)-medium"))
        for role in [
            "page", "surface", "code", "text", "link", "high", "partial", "low", "increase",
            "decrease", "lines", "regions", "branches", "conditions",
        ] {
            #expect(message.contains(role))
        }
    }

    @Test func aReportColourIsNotHeldToTheBrandColoursContrastLimits() throws {
        let appearance = try ReportAppearance(overrides: ["light-high": "#ffffff"])
        #expect(additions(appearance).contains("--hit: #ffffff;"))
    }

    @Test func aBrandColourKeepsItsDerivedColoursBesideAReportColour() throws {
        let appearance = try ReportAppearance(overrides: [
            "light-link": "#651a60", "light-high": Self.chosen,
        ])
        #expect(additions(appearance).contains("--accent: #651a60;"))
        #expect(additions(appearance).contains("--hit: #123456;"))
        #expect(additions(appearance).contains("--muted: color-mix("))
    }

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
