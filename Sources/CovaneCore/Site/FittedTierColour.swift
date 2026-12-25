/// A tier's colours on a tinted page, where the fixed ones look muddy: each tier takes the
/// end of its own hue family farther from the page's hue (docs/DECISIONS.md, D4).
struct FittedTierColour {
    /// For numbers.
    let text: ReportColour
    /// For bars and other marks.
    let mark: ReportColour

    /// The OKLCH chroma above which a page is tinted: above Slate Blue's own pages, and
    /// about where a tint is first noticed.
    private static let minimumTintChroma = 0.02
    /// The two ends of each tier's OKLCH hues, and the shade a tinted dark page draws it in:
    /// about its default dark colour's, with red low enough to stay apart from amber where
    /// their hues are closest.
    private static let families = [
        "high": (ends: (145.0, 180.0), dark: (lightness: 0.79, chroma: 0.105)),
        "partial": (ends: (60.0, 80.0), dark: (lightness: 0.82, chroma: 0.115)),
        "low": (ends: (15.0, 30.0), dark: (lightness: 0.78, chroma: 0.125)),
    ]
    /// The OKLCH chroma the colours of a light page reach for, where sRGB has it.
    private static let lightChroma = 0.17
    /// Above WCAG's 4.5:1, for the darker backgrounds numbers also sit on.
    private static let minimumTextContrast = 6.0
    /// WCAG's minimum for graphical objects.
    private static let minimumMarkContrast = 3.0
    private static let lightnessStep = 0.002

    /// By tier role, or none where the page is not tinted.
    static func tiers(on page: ReportColour, theme: String) -> [String: FittedTierColour] {
        guard page.chroma > minimumTintChroma else { return [:] }
        return families.mapValues { family in
            let (first, second) = family.ends
            let hue =
                separation(first, page.hue) > separation(second, page.hue) ? first : second
            guard theme == "light" else {
                let colour = ReportColour.mostSaturated(
                    lightness: family.dark.lightness, hue: hue, upTo: family.dark.chroma)
                return FittedTierColour(text: colour, mark: colour)
            }
            return FittedTierColour(
                text: brightest(hue: hue, on: page, atLeast: minimumTextContrast),
                mark: brightest(hue: hue, on: page, atLeast: minimumMarkContrast))
        }
    }

    /// Degrees between two hues, the short way round the circle.
    private static func separation(_ hue: Double, _ other: Double) -> Double {
        let apart = abs(hue - other)
        return min(apart, 360 - apart)
    }

    /// The lightest shade of the hue with the contrast, for a light page, where one exists.
    private static func brightest(
        hue: Double, on page: ReportColour, atLeast contrast: Double
    ) -> ReportColour {
        var lightness = 1.0
        var shade = ReportColour.mostSaturated(lightness: lightness, hue: hue, upTo: lightChroma)
        while shade.contrast(with: page) < contrast, lightness > 0 {
            lightness -= lightnessStep
            shade = ReportColour.mostSaturated(lightness: lightness, hue: hue, upTo: lightChroma)
        }
        return shade
    }
}
