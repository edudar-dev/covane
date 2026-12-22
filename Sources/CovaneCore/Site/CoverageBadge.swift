/// The line coverage badge of a published site: a flat, shields-style SVG (DESIGN.md D4,
/// D9).
public struct CoverageBadge: Sendable {
    /// The badge's name at the site root.
    public static let fileName = "badge.svg"

    private static let label = "coverage"
    private static let noDataText = "no data"
    private static let noDataFill = "#6e6e6e"
    private static let textPadding = 5
    /// Verdana's advance widths at the badge's 11 px, so it can be sized without a font.
    private static let advanceWidths: [Character: Double] = [
        ".": 4, "%": 11.84, " ": 3.87, "a": 6.61, "c": 5.73, "d": 6.85, "e": 6.55, "g": 6.85,
        "n": 6.96, "o": 6.68, "r": 4.69, "t": 4.33, "v": 6.51,
    ]
    /// Verdana gives all ten digits, the only characters not listed above, one width.
    private static let digitWidth = 6.99

    private let value: String
    private let valueFill: String

    /// - Parameter run: the run whose line coverage the badge shows; with nil, or a run
    ///   without coverage, it says "no data".
    public init(showing run: RunTotals?, thresholds: CoverageThresholds = .defaults) {
        guard let run, run.unavailable == nil else {
            value = Self.noDataText
            valueFill = Self.noDataFill
            return
        }
        let lines = LineSummary(count: run.lines.total, covered: run.lines.covered)
        value = lines.percentText
        valueFill = Self.fill(for: lines.tier(using: thresholds))
    }

    public var svg: String {
        let labelLength = Self.textLength(of: Self.label)
        let valueLength = Self.textLength(of: value)
        let labelWidth = labelLength + 2 * Self.textPadding
        let valueWidth = valueLength + 2 * Self.textPadding
        return TemplateRenderer.embedded.renderEmbedded(
            "badge",
            with: .object([
                "description": .string("\(Self.label): \(value)"),
                "width": .string(String(labelWidth + valueWidth)),
                "label": .string(Self.label),
                "labelWidth": .string(String(labelWidth)),
                "labelCenter": .string(String(Double(labelWidth) / 2)),
                "labelLength": .string(String(labelLength)),
                "value": .string(value),
                "valueFill": .string(valueFill),
                "valueWidth": .string(String(valueWidth)),
                "valueCenter": .string(String(Double(labelWidth) + Double(valueWidth) / 2)),
                "valueLength": .string(String(valueLength)),
            ])
        )
    }

    /// The light theme's tier colours (D4): white text reads on them, and they stand out
    /// from GitHub's light and dark pages alike.
    private static func fill(for tier: CoverageTier) -> String {
        switch tier {
        case .high: "#167354"
        case .medium: "#905611"
        case .low: "#ad4137"
        }
    }

    private static func textLength(of text: String) -> Int {
        Int(text.reduce(0) { $0 + advanceWidths[$1, default: digitWidth] }.rounded())
    }
}
