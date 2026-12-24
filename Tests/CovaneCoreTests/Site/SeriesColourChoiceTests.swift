import Testing

@testable import CovaneCore

@Suite struct SeriesColourChoiceTests {
    private static let themes = ["light", "dark"]
    private static let series = SeriesColourChoice.roles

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
