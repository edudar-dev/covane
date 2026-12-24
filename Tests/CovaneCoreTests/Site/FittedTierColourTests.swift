import Testing

@testable import CovaneCore

@Suite struct FittedTierColourTests {
    private static let lightTints = ["#fff8c5", "#e6ffe6", "#fff5b8", "#fdf6e3", "#e6f7ff"]
    private static let darkTints = ["#1e1e2e", "#002b36", "#0c2414", "#221c00", "#2a0f1c"]
    private static let tints =
        lightTints.map { ("light", $0) } + darkTints.map { ("dark", $0) }
    private static let tiers = ["high", "partial", "low"]
    private static let textTokens = ["hit", "partial", "miss"]
    private static let markTokens = ["hit-mark", "partial-mark", "miss-mark"]

    private static let minimumTextContrast = 6.0
    private static let minimumMarkContrast = 3.0
    /// The closest two colours that mean different things may be (see the warnings).
    private static let minimumDifference = 0.07

    /// The colours a theme's appended rule gives the tier tokens.
    private func written(
        _ overrides: [String: String], theme: String
    ) throws -> [String: String] {
        let appearance = try ReportAppearance(overrides: overrides)
        let additions = appearance.stylesheet.dropFirst(SiteStylesheet.contents.count)
        let start = "@media (prefers-color-scheme: \(theme)) {"
        guard
            let block = additions.components(separatedBy: start).dropFirst().first?
                .components(separatedBy: "\n}\n").first
        else { return [:] }
        let tokens = Self.textTokens + Self.markTokens
        return Dictionary(
            uniqueKeysWithValues: block.split(separator: "\n").compactMap { line in
                let parts = line.split(separator: ":", maxSplits: 1)
                guard parts.count == 2 else { return nil }
                let name = parts[0].trimmingCharacters(in: .whitespaces).dropFirst(2)
                let value = parts[1].trimmingCharacters(in: .whitespaces).dropLast()
                return tokens.contains(String(name)) ? (String(name), String(value)) : nil
            })
    }

    private func colours(_ page: String, theme: String) throws -> [String: ReportColour] {
        try written(["\(theme)-page": page], theme: theme)
            .compactMapValues { ReportColour(hex: $0) }
    }

    @Test(arguments: tints)
    func aTintedPageGetsEveryTierColour(theme: String, page: String) throws {
        let fitted = try colours(page, theme: theme)
        #expect(Set(fitted.keys) == Set(Self.textTokens + Self.markTokens))
    }

    @Test(arguments: tints)
    func fittedNumbersAreReadableOnTheirPage(theme: String, page: String) throws {
        let fitted = try colours(page, theme: theme)
        let background = try #require(ReportColour(hex: page))
        for token in Self.textTokens {
            #expect(
                try #require(fitted[token]).contrast(with: background) >= Self.minimumTextContrast)
        }
    }

    @Test(arguments: tints)
    func fittedBarsStandOutFromTheirPage(theme: String, page: String) throws {
        let fitted = try colours(page, theme: theme)
        let background = try #require(ReportColour(hex: page))
        for token in Self.markTokens {
            #expect(
                try #require(fitted[token]).contrast(with: background) >= Self.minimumMarkContrast)
        }
    }

    @Test(arguments: tints)
    func fittedTiersStayApart(theme: String, page: String) throws {
        let fitted = try colours(page, theme: theme)
        for tokens in [Self.textTokens, Self.markTokens] {
            for (index, token) in tokens.enumerated() {
                for other in tokens[(index + 1)...] {
                    let difference = try #require(fitted[token])
                        .difference(from: try #require(fitted[other]))
                    #expect(difference >= Self.minimumDifference, "\(token) and \(other)")
                }
            }
        }
    }

    @Test(arguments: lightTints)
    func lightBarsAreBrighterThanLightNumbers(page: String) throws {
        let fitted = try colours(page, theme: "light")
        for (text, mark) in zip(Self.textTokens, Self.markTokens) {
            #expect(try #require(fitted[mark]).luminance > (try #require(fitted[text])).luminance)
        }
    }

    @Test(arguments: darkTints)
    func darkBarsReuseTheNumberColours(page: String) throws {
        let fitted = try written(["dark-page": page], theme: "dark")
        for (text, mark) in zip(Self.textTokens, Self.markTokens) {
            #expect(fitted[mark] != nil && fitted[mark] == fitted[text])
        }
    }

    /// Yellow, green, blue and pink pages, with the OKLCH hue each tier should take.
    @Test(arguments: [
        ("light", "#fff8c5", [180.0, 60, 15]), ("light", "#e6ffe6", [180, 60, 15]),
        ("light", "#e6f7ff", [145, 60, 30]), ("dark", "#2a0f1c", [180, 80, 30]),
    ])
    func eachTierTakesTheEndOfItsFamilyFartherFromThePage(
        theme: String, page: String, hues: [Double]
    ) throws {
        /// Degrees that rounding to eight bits a channel may move a hue.
        let tolerance = 2.0
        let fitted = try colours(page, theme: theme)
        for (token, hue) in zip(Self.textTokens + Self.markTokens, hues + hues) {
            #expect(abs(try #require(fitted[token]).hue - hue) < tolerance, "\(token)")
        }
    }

    @Test(arguments: [
        [:], ["hue": "100"], ["light-page": "#fffafa", "dark-page": "#0d1117"],
        ["light-link": "#651a60"],
    ])
    func anUntintedPageKeepsTheStylesheetsTierColours(overrides: [String: String]) throws {
        for theme in ["light", "dark"] {
            #expect(try written(overrides, theme: theme).isEmpty)
        }
    }

    @Test func onlyTheTintedThemeIsFitted() throws {
        let overrides = ["light-page": "#fff8c5", "dark-page": "#0d1117"]
        #expect(try !written(overrides, theme: "light").isEmpty)
        #expect(try written(overrides, theme: "dark").isEmpty)
    }

    @Test(arguments: tiers)
    func aColourTheProjectSetsWins(role: String) throws {
        let chosen = "#123456"
        let fitted = try written(
            ["light-page": "#fff8c5", "light-\(role)": chosen], theme: "light")
        let index = try #require(Self.tiers.firstIndex(of: role))
        #expect(fitted[Self.textTokens[index]] == chosen)
        #expect(fitted[Self.markTokens[index]] == chosen)
        #expect(Set(fitted.values).count > 1)
    }

    @Test(arguments: tints)
    func fittedTiersStayApartFromTheDefaultSeriesAndLink(theme: String, page: String) throws {
        let fitted = try colours(page, theme: theme)
        let link = try #require(ThemePalette.brandDefaults(for: theme)["link"])
        var others = ThemePalette.defaults(for: theme)
            .filter { !Self.tiers.contains($0.key) }
            .compactMapValues { ReportColour(hex: $0) }
        others["link"] = ReportColour(
            lightness: link.lightness, chroma: link.chroma, hue: ThemePalette.defaultHue)
        for token in Self.textTokens + Self.markTokens {
            for (role, other) in others {
                let difference = try #require(fitted[token]).difference(from: other)
                #expect(difference >= Self.minimumDifference, "\(token) and \(role)")
            }
        }
    }

    @Test func warningsCompareWithTheFittedColours() throws {
        let page = "#fff8c5"
        let low = try #require(try written(["light-page": page], theme: "light")["miss"])
        let appearance = try ReportAppearance(overrides: [
            "light-page": page, "light-regions": low,
        ])
        #expect(
            appearance.warnings.contains("light-low and light-regions are too alike to tell apart.")
        )
    }
}
