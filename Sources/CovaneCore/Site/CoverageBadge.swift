/// The line coverage badge of a published site: an SVG in the look of the report's
/// masthead, with Covane's logo and dark colours whatever the report's (DESIGN.md D4, D9).
public struct CoverageBadge: Sendable {
    /// The badge's name at the site root.
    public static let fileName = "badge-lines.svg"

    private static let label = "line coverage"
    private static let noDataText = "no data"
    private static let noDataColour = "#a9b4be"

    /// Where the label starts, right of the logo.
    private static let labelX = 23
    /// The label's width in italic Georgia at 12 px.
    private static let labelLength = 72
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

    private let value: String
    private let valueColour: String

    /// - Parameter run: the run whose line coverage the badge shows; with nil, or a run
    ///   without coverage, it says "no data".
    public init(showing run: RunTotals?, thresholds: CoverageThresholds = .defaults) {
        guard let run, run.unavailable == nil else {
            value = Self.noDataText
            valueColour = Self.noDataColour
            return
        }
        let lines = LineSummary(count: run.lines.total, covered: run.lines.covered)
        value = lines.percentText
        valueColour = Self.colour(for: lines.tier(using: thresholds))
    }

    public var svg: String {
        let valueLength = Int(
            value.reduce(0) { $0 + Self.advanceWidths[$1, default: Self.widestAdvanceWidth] }
                .rounded())
        let dividerX = Self.labelX + Self.labelLength + Self.labelTrailingGap
        let width = dividerX + valueLength + 2 * Self.valuePadding
        return TemplateRenderer.embedded.renderEmbedded(
            "badge",
            with: .object([
                "description": .string("\(Self.label): \(value)"),
                "width": .string(String(width)),
                "label": .string(Self.label),
                "labelLength": .string(String(Self.labelLength)),
                "dividerX": .string(String(dividerX)),
                "ruleX": .string(String(dividerX + 1)),
                "ruleWidth": .string(String(width - dividerX - 1)),
                "value": .string(value),
                "valueFill": .string(valueColour),
                "valueX": .string(String(dividerX + Self.valuePadding)),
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
