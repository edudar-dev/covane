import Testing

@testable import CovaneCore

@Suite struct SeriesColourChoiceTests {
    private static let themes = ["light", "dark"]
    private static let series = SeriesColourChoice.roles
    private static let tiers = ["high", "partial", "low"]

    /// Schemes as options, each changing something a series colour could collide with.
    private static let schemes: [[String: String]] = [
        ["hue": "100"], ["hue": "200"], ["hue": "320"],
        ["light-page": "#fff8c5", "dark-page": "#002b36"],
        ["light-page": "#e6ffe6", "dark-page": "#2a0f1c"],
        ["light-link": "#651a60", "dark-link": "#e9a8e4"],
        ["light-high": "#1668dc", "dark-high": "#4f9dff"],
    ]

    private func palette(_ overrides: [String: String], theme: String) -> ThemePalette {
        let chosen = Dictionary(
            uniqueKeysWithValues: overrides.compactMap { key, value in
                key.hasPrefix("\(theme)-")
                    ? (String(key.dropFirst(theme.count + 1)), value) : nil
            })
        let hue = overrides["hue"].flatMap(Double.init) ?? ThemePalette.defaultHue
        return ThemePalette(theme: theme, hue: hue, chosen: chosen)
    }

    /// What the appearance appends to the report's stylesheet.
    private func additions(_ overrides: [String: String]) throws -> String {
        let stylesheet = try ReportAppearance(overrides: overrides).stylesheet
        return String(stylesheet.dropFirst(SiteStylesheet.contents.count))
    }

    @Test(arguments: themes)
    func theColoursChosenStandApartFromThoseGivenAndEachOther(theme: String) {
        let taken = Array(SeriesColourChoice.candidates(for: theme).prefix(2))
        let chosen = SeriesColourChoice.colours(
            for: Self.series, theme: theme, apartFrom: taken)
        let colours = Self.series.compactMap { chosen[$0] }
        #expect(colours.count == Self.series.count)
        for (index, colour) in colours.enumerated() {
            for other in taken + colours.dropFirst(index + 1) {
                let apart = SeriesColourChoice.separation(colour, other)
                #expect(apart >= 1, "\(colour.hex) and \(other.hex)")
            }
        }
    }

    /// Some other set is farther apart, but not to any reader's benefit.
    @Test(arguments: themes)
    func theDefaultsAreTakenWhereNothingIsNearThem(theme: String) {
        let chosen = SeriesColourChoice.colours(for: Self.series, theme: theme, apartFrom: [])
        let defaults = ThemePalette.defaults(for: theme)
        for role in Self.series {
            #expect(chosen[role]?.hex == defaults[role], "\(role)")
        }
    }

    /// With the alternatives taken, only the defaults are left to choose.
    @Test(arguments: themes)
    func eachSeriesKeepsItsDefaultWhereThatIsChosen(theme: String) {
        let candidates = SeriesColourChoice.candidates(for: theme)
        let chosen = SeriesColourChoice.colours(
            for: Self.series, theme: theme,
            apartFrom: Array(candidates.dropFirst(Self.series.count)))
        let defaults = ThemePalette.defaults(for: theme)
        for role in Self.series {
            #expect(chosen[role]?.hex == defaults[role], "\(role)")
        }
    }

    @Test(arguments: [
        [:], ["hue": "100"], ["light-surface": "#fefefe", "dark-code": "#000000"],
        ["light-page": "#fff8c5"], ["light-link": "#651a60"],
    ])
    func theDefaultSeriesColoursStayWhileNothingComesNearThem(
        overrides: [String: String]
    ) throws {
        #expect(try !additions(overrides).contains("--series-"))
    }

    @Test(arguments: themes, schemes)
    func theSeriesStandApartFromTheSchemeAndEachOther(
        theme: String, overrides: [String: String]
    ) throws {
        let shown = palette(overrides, theme: theme).shown
        let others = ["page", "link", "conditions"] + Self.tiers
        for (index, role) in Self.series.enumerated() {
            for other in others + Self.series.dropFirst(index + 1) {
                let apart = SeriesColourChoice.separation(
                    try #require(shown[role]), try #require(shown[other]))
                #expect(apart >= 1, "\(theme) \(role) and \(other)")
            }
        }
    }

    @Test(arguments: schemes)
    func theSameSettingsAlwaysGiveTheSameColours(overrides: [String: String]) throws {
        #expect(try additions(overrides) == additions(overrides))
    }

    /// Pinned, so that a platform or a change that picks differently shows.
    @Test func aLinkTakingTheLinesColourMovesOnlyLines() throws {
        let chosen = try additions(["light-link": "#5b3fb0"])
        #expect(chosen.contains("--series-lines: #27408b;"))
        #expect(!chosen.contains("--series-regions"))
        #expect(!chosen.contains("--series-branches"))
    }

    @Test func onlyTheChangedThemeGetsNewSeriesColours() throws {
        let chosen = try additions(["dark-link": "#e9a8e4"])
        #expect(chosen.contains("(prefers-color-scheme: dark)"))
        #expect(!chosen.contains("(prefers-color-scheme: light)"))
    }

    @Test(arguments: themes, series)
    func aSeriesColourTheProjectSetsWinsAndTheOthersAvoidIt(
        theme: String, role: String
    ) throws {
        // The first candidate that is no series' default.
        let taken = SeriesColourChoice.candidates(for: theme)[Self.series.count]
        let palette = palette(["\(theme)-\(role)": taken.hex], theme: theme)
        #expect(palette.shown[role]?.hex == taken.hex)
        #expect(palette.automatic[role] == nil)
        for other in Self.series where other != role {
            let colour = try #require(palette.automatic[other])
            #expect(SeriesColourChoice.separation(colour, taken) >= 1, "\(other)")
        }
    }

    @Test(arguments: themes, series)
    func settingASeriesToAColourNearNoDefaultLeavesTheOthersTheirs(
        theme: String, role: String
    ) throws {
        // The last candidate, brown, is near none of the defaults.
        let taken = try #require(SeriesColourChoice.candidates(for: theme).last)
        let palette = palette(["\(theme)-\(role)": taken.hex], theme: theme)
        let defaults = ThemePalette.defaults(for: theme)
        for other in Self.series where other != role {
            #expect(palette.automatic[other]?.hex == defaults[other], "\(other)")
        }
    }

    /// The least contrasting pages a theme accepts.
    @Test(arguments: [("light", "#f4f4f4", "#ffffff"), ("dark", "#2b2b2b", "#111111")])
    func everyCandidateStandsOutFromAnyPageAndItsCheckMark(
        theme: String, page: String, checkMark: String
    ) throws {
        let minimumContrast = 3.0
        let candidates = SeriesColourChoice.candidates(for: theme)
        #expect(candidates.count > Self.series.count)
        for candidate in candidates {
            for background in [page, checkMark] {
                let contrast = candidate.contrast(with: try #require(ReportColour(hex: background)))
                #expect(contrast >= minimumContrast, "\(candidate.hex) on \(background)")
            }
        }
    }

    @Test(arguments: themes)
    func noTwoCandidatesAreNearlyTheSameColour(theme: String) {
        let candidates = SeriesColourChoice.candidates(for: theme)
        for (index, candidate) in candidates.enumerated() {
            for other in candidates.dropFirst(index + 1) {
                #expect(
                    candidate.difference(from: other) >= SeriesColourChoice.minimumDifference,
                    "\(candidate.hex) and \(other.hex)")
            }
        }
    }

    @Test(arguments: ColourDeficiency.allCases)
    func aGreyLooksTheSameWithAnyDeficiency(deficiency: ColourDeficiency) throws {
        let grey = try #require(ReportColour(hex: "#808080"))
        #expect(grey.seen(with: deficiency).hex == grey.hex)
    }

    @Test(arguments: [ColourDeficiency.protanopia, .deuteranopia])
    func redAndGreenDrawTogetherWithoutRedGreenVision(deficiency: ColourDeficiency) throws {
        let red = try #require(ReportColour(hex: "#c0392b"))
        let green = try #require(ReportColour(hex: "#3d7d22"))
        let seen = red.seen(with: deficiency).difference(from: green.seen(with: deficiency))
        #expect(seen < red.difference(from: green) / 2)
    }
}
