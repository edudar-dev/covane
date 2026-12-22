/// The coverage badges of a published site: SVGs in the look of the report's masthead,
/// with Covane's logo and dark colours whatever the report's (DESIGN.md D4, D9).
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
    private static let noData = Figure(value: "no data", colour: "#a9b4be")

    /// Where the label starts, right of the logo.
    private static let labelX = 23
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

    /// The badges to write at the site root: `badge-lines.svg` for line coverage and
    /// `badge-regions.svg` for region coverage.
    ///
    /// - Parameter run: the run whose coverage the badges show. A badge says "no data"
    ///   with nil, a run without coverage, or a run that lacks its metric.
    public static func files(
        showing run: RunTotals?, thresholds: CoverageThresholds = .defaults
    ) -> [CoverageSite.File] {
        let measured = run.flatMap { $0.unavailable == nil ? $0 : nil }
        let lines = figure(measured?.lines, thresholds: thresholds)
        let regions = figure(measured?.regions, thresholds: thresholds)
        return [
            CoverageSite.File(path: "badge-lines.svg", contents: svg(lineLabel, lines)),
            CoverageSite.File(path: "badge-regions.svg", contents: svg(regionLabel, regions)),
        ]
    }

    private static func figure(
        _ count: RunTotals.Lines?, thresholds: CoverageThresholds
    ) -> Figure {
        guard let count else { return noData }
        let share = CoverageCount(total: count.total, covered: count.covered)
        return Figure(value: share.percentText, colour: colour(for: share.tier(using: thresholds)))
    }

    private static func svg(_ label: Label, _ figure: Figure) -> String {
        let valueLength = Int(
            figure.value.reduce(0) { $0 + advanceWidths[$1, default: widestAdvanceWidth] }
                .rounded())
        let dividerX = labelX + label.length + labelTrailingGap
        let width = dividerX + valueLength + 2 * valuePadding
        return TemplateRenderer.embedded.renderEmbedded(
            "badge",
            with: .object([
                "description": .string("\(label.text): \(figure.value)"),
                "width": .string(String(width)),
                "label": .string(label.text),
                "labelLength": .string(String(label.length)),
                "dividerX": .string(String(dividerX)),
                "ruleX": .string(String(dividerX + 1)),
                "ruleWidth": .string(String(width - dividerX - 1)),
                "value": .string(figure.value),
                "valueFill": .string(figure.colour),
                "valueX": .string(String(dividerX + valuePadding)),
                "valueLength": .string(String(valueLength)),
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
