import Foundation

/// One theme's colours as a page shows them: the project's where set, else the defaults,
/// with the tiers fitted to a tinted page.
struct ThemePalette {
    static let defaultHue = 245.0

    private static let tiers = ["high", "partial", "low"]
    private static let changes = ["increase", "decrease"]
    static let series = ["lines", "regions", "branches", "conditions"]

    /// WCAG's minimum for small text, which tiers and changes colour.
    private static let minimumNumberContrast = 4.5
    /// WCAG's minimum for graphical objects, which series lines and dots are.
    private static let minimumSeriesContrast = 3.0

    /// Colours that mean different things, so a reader has to tell them apart.
    private static let distinctPairs: [(String, String)] =
        pairs(of: tiers) + pairs(of: changes) + pairs(of: series)
        + tiers.flatMap { tier in series.map { (tier, $0) } }
        + (tiers + changes + series).map { ("link", $0) }

    let theme: String
    /// The project's colours by role.
    let chosen: [String: String]
    /// Every colour by role, as the report's pages show it.
    let shown: [String: ReportColour]

    /// The colours chosen for the series the project left unset, by role.
    let automatic: [String: ReportColour]

    /// The tier colours of a tinted page, for the tiers the project left unset.
    let fitted: [String: FittedTierColour]

    /// `chosen` holds the project's colours by role, already validated as `#RRGGBB`.
    init(theme: String, hue: Double, chosen: [String: String]) {
        self.theme = theme
        self.chosen = chosen
        let brand = Self.brandDefaults(for: theme).mapValues {
            ReportColour(lightness: $0.lightness, chroma: $0.chroma, hue: hue)
        }
        var shown = brand.merging(
            Self.defaults(for: theme).merging(chosen) { _, own in own }
                .compactMapValues { ReportColour(hex: $0) }
        ) { _, own in own }
        shown["conditions"] = shown["conditions"] ?? shown["text"]
        let tinted = shown["page"].map { FittedTierColour.tiers(on: $0, theme: theme) } ?? [:]
        fitted = tinted.filter { chosen[$0.key] == nil }
        shown.merge(fitted.mapValues(\.text)) { _, fitted in fitted }
        automatic = Self.automaticSeries(beside: shown, theme: theme, chosen: chosen)
        shown.merge(automatic) { _, automatic in automatic }
        shown["increase"] = shown["increase"] ?? shown["high"]
        shown["decrease"] = shown["decrease"] ?? shown["low"]
        self.shown = shown
    }

    private static func automaticSeries(
        beside shown: [String: ReportColour], theme: String, chosen: [String: String]
    ) -> [String: ReportColour] {
        let unset = SeriesColourChoice.roles.filter { chosen[$0] == nil }
        let taken = SeriesColourChoice.roles.filter { chosen[$0] != nil }
        return SeriesColourChoice.colours(
            for: unset, theme: theme,
            apartFrom: (["page", "link", "conditions"] + tiers + taken).compactMap { shown[$0] })
    }

    /// The brand colours the warnings measure against, which the stylesheet writes in OKLCH
    /// at the report's hue.
    static func brandDefaults(for theme: String) -> [String: (lightness: Double, chroma: Double)] {
        theme == "light"
            ? ["page": (0.975, 0.010), "link": (0.45, 0.115), "text": (0.22, 0.020)]
            : ["page": (0.15, 0.014), "link": (0.76, 0.095), "text": (0.93, 0.010)]
    }

    /// The stylesheet's colours for the roles it writes as `#RRGGBB`.
    static func defaults(for theme: String) -> [String: String] {
        theme == "light"
            ? [
                "high": "#167354", "partial": "#905611", "low": "#ad4137",
                "lines": "#6a4fc0", "regions": "#c84b9b", "branches": "#088298",
            ]
            : [
                "high": "#73cfaa", "partial": "#eabb67", "low": "#ff9b8c",
                "lines": "#8f7ae6", "regions": "#e06aae", "branches": "#3dd2f1",
            ]
    }

    /// The chosen coverage, change and series colours that are too faint on the page, or
    /// too alike to a colour that means something else.
    var warnings: [String] { faintColours + alikeColours }

    private var faintColours: [String] {
        (Self.tiers + Self.changes + Self.series).compactMap { role in
            guard chosen[role] != nil, let colour = shown[role], let page = shown["page"] else {
                return nil
            }
            let minimum =
                Self.series.contains(role)
                ? Self.minimumSeriesContrast : Self.minimumNumberContrast
            let contrast = colour.contrast(with: page)
            guard contrast < minimum else { return nil }
            // Rounded down, so that a failing ratio never prints as the minimum.
            let measured = String(format: "%.1f", (contrast * 10).rounded(.down) / 10)
            return "\(theme)-\(role) is too faint on the page: \(measured):1, below \(minimum):1."
        }
    }

    private var alikeColours: [String] {
        Self.distinctPairs.compactMap { first, second in
            guard isAlikeByChoice(first, second) else { return nil }
            return "\(theme)-\(first) and \(theme)-\(second) are too alike to tell apart."
        }
    }

    private func isAlikeByChoice(_ first: String, _ second: String) -> Bool {
        // A project's link colour alone is no reason to warn about the defaults.
        let isChosen = [first, second].contains { $0 != "link" && chosen[$0] != nil }
        guard isChosen, let one = shown[first], let other = shown[second] else { return false }
        return one.difference(from: other) < SeriesColourChoice.minimumDifference
    }

    /// The colours a settings file can name without changing the theme: the project's, the
    /// automatic series and the fitted tiers whose numbers and bars share one colour.
    var settable: [String: String] {
        let shared = fitted.filter { $0.value.text.hex == $0.value.mark.hex }
        return chosen.merging(automatic.mapValues(\.hex)) { own, _ in own }
            .merging(shared.mapValues(\.text.hex)) { own, _ in own }
    }

    /// Says which fitted tiers `settable` leaves out, with the colours they have.
    var unsettableNotes: [String] {
        Self.tiers.compactMap { tier in
            guard let colour = fitted[tier], colour.text.hex != colour.mark.hex else { return nil }
            return "\(theme)-\(tier) is fitted to the page and left out of the block, as its "
                + "numbers (\(colour.text.hex)) and bars (\(colour.mark.hex)) differ; "
                + "setting \(theme)-\(tier) colours both."
        }
    }

    /// Where a colour in `automatic` is still not apart from the link, a tier or another
    /// of the recorded series. Pairs that `warnings` names are left out.
    func seriesWarnings(recorded: Set<String>) -> [String] {
        let drawn = Self.series.filter(recorded.contains)
        return drawn.enumerated().flatMap { index, series in
            (["link"] + Self.tiers + drawn[..<index]).compactMap { neighbour in
                // The one Covane chose is the one for the project to set.
                let pair =
                    automatic[series] != nil ? (series, neighbour) : (neighbour, series)
                guard let colour = automatic[pair.0], let other = shown[pair.1],
                    SeriesColourChoice.separation(colour, other) < SeriesColourChoice.separated,
                    !isAlikeByChoice(pair.0, pair.1)
                else { return nil }
                return "the automatic \(theme)-\(pair.0) is too like \(theme)-\(pair.1), "
                    + "counting colour-blind vision; set \(theme)-\(pair.0)."
            }
        }
    }

    private static func pairs(of roles: [String]) -> [(String, String)] {
        roles.indices.flatMap { index in
            roles[(index + 1)...].map { (roles[index], $0) }
        }
    }
}
