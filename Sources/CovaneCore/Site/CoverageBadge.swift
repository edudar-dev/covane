/// The coverage badges of a published site: SVGs in the look of the report's masthead,
/// with Covane's logo and dark colours whatever the report's (DECISIONS.md D4, D9).
public enum CoverageBadge {
    /// What a badge calls a metric, with that text's width in italic Georgia at 12 px.
    private struct Label {
        let text: String
        let length: Int
    }

    /// A metric's value as a badge writes it, in the colour it takes.
    private struct Figure {
        let value: String
        let colour: String
    }

    private static let lineLabel = Label(text: "line coverage", length: 72)
    private static let regionLabel = Label(text: "region coverage", length: 87)
    private static let linesInCombined = Label(text: "lines", length: 25)
    private static let regionsInCombined = Label(text: "regions", length: 40)
    private static let noData = Figure(value: "no data", colour: "#a9b4be")

    /// One metric of a badge: its label, a divider, then its value over a rule.
    private struct Part {
        let label: Label
        let figure: Figure
    }

    /// Where the first label starts, right of the logo.
    private static let firstLabelX = 23
    private static let partGap = 4
    private static let labelTrailingGap = 4
    private static let valuePadding = 7
    /// The advance widths of bold Georgia at 13 px, for every character a value can hold,
    /// so the badge can be sized without a font.
    private static let advanceWidths: [Character: Double] = [
        "0": 9.12, "1": 6.37, "2": 8.14, "3": 8.12, "4": 8.44, "5": 7.79, "6": 8.42,
        "7": 7.2, "8": 8.79, "9": 8.42, ".": 4.27, "%": 11.43, " ": 3.3, "a": 7.74,
        "d": 8.62, "n": 8.97, "o": 8.26, "t": 5.17,
    ]
    /// Only satisfies the lookup above; an unlisted character would get ample room.
    private static let widestAdvanceWidth = 11.43

    private static let combinedPath = "badge.svg"
    private static let linesPath = "badge-lines.svg"
    private static let regionsPath = "badge-regions.svg"
    /// As long as raw.githubusercontent.com lets a badge be cached.
    private static let cacheLifetimeInSeconds = 300

    /// The paths of the badges, below the site root.
    public static let paths = [combinedPath, linesPath, regionsPath]

    /// What a cloud store serves a badge with. GitHub's image proxy follows the origin's
    /// cache lifetime, so a short one lets a README show a new value soon.
    public static let headers = ObjectHeaders(
        contentType: "image/svg+xml", cacheControl: "max-age=\(cacheLifetimeInSeconds)")

    /// The badges to write at the site root: `badge.svg` for line and region coverage
    /// together, `badge-lines.svg` and `badge-regions.svg` for each alone.
    ///
    /// - Parameter run: the run whose coverage the badges show. A badge says "no data"
    ///   for a metric when `run` is nil, has no complete coverage, or lacks that metric.
    public static func files(
        showing run: RunTotals?, thresholds: CoverageThresholds = .defaults
    ) -> [CoverageSite.File] {
        let measured = run.flatMap { $0.hasCompleteCoverage ? $0 : nil }
        let lines = figure(measured?.lines, thresholds: thresholds)
        let regions = figure(measured?.regions, thresholds: thresholds)
        let combined = [
            Part(label: linesInCombined, figure: lines),
            Part(label: regionsInCombined, figure: regions),
        ]
        return [
            CoverageSite.File(
                path: combinedPath,
                contents: svg(
                    combined,
                    description: "coverage: lines \(lines.value), regions \(regions.value)")),
            CoverageSite.File(
                path: linesPath,
                contents: svg(
                    [Part(label: lineLabel, figure: lines)],
                    description: "\(lineLabel.text): \(lines.value)")),
            CoverageSite.File(
                path: regionsPath,
                contents: svg(
                    [Part(label: regionLabel, figure: regions)],
                    description: "\(regionLabel.text): \(regions.value)")),
        ]
    }

    private static func figure(
        _ count: RunTotals.Lines?, thresholds: CoverageThresholds
    ) -> Figure {
        guard let count else { return noData }
        let share = CoverageCount(total: count.total, covered: count.covered)
        return Figure(value: share.percentText, colour: colour(for: share.tier(using: thresholds)))
    }

    private static func svg(_ parts: [Part], description: String) -> String {
        var width = firstLabelX - partGap
        var values: [TemplateValue] = []
        for part in parts {
            let labelX = width + partGap
            let valueLength = Int(
                part.figure.value.reduce(0) {
                    $0 + advanceWidths[$1, default: widestAdvanceWidth]
                }.rounded())
            let dividerX = labelX + part.label.length + labelTrailingGap
            width = dividerX + valueLength + 2 * valuePadding
            values.append(
                .object([
                    "label": .string(part.label.text),
                    "labelX": .string(String(labelX)),
                    "labelLength": .string(String(part.label.length)),
                    "dividerX": .string(String(dividerX)),
                    "ruleX": .string(String(dividerX + 1)),
                    "ruleWidth": .string(String(width - dividerX - 1)),
                    "value": .string(part.figure.value),
                    "valueFill": .string(part.figure.colour),
                    "valueX": .string(String(dividerX + valuePadding)),
                    "valueLength": .string(String(valueLength)),
                ]))
        }
        return TemplateRenderer.embedded.renderEmbedded(
            "badge",
            with: .object([
                "description": .string(description),
                "width": .string(String(width)),
                "parts": .array(values),
            ])
        )
    }

    /// The report's dark theme tier colours (`--hit`, `--partial`, `--miss`), which read
    /// on the navy plate.
    private static func colour(for tier: CoverageTier) -> String {
        switch tier {
        case .high: "#73cfaa"
        case .medium: "#eabb67"
        case .low: "#ff9b8c"
        }
    }
}
