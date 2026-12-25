import Foundation

/// How a module or file stands across every metric it has: the mean of their shares, so
/// each metric counts equally however many items it has (DECISIONS.md D4).
struct OverallCoverage {
    /// 0 to 100.
    let percent: Double
    /// The overall share and each metric's, such as
    /// `Overall 75.0%: lines 80.0%, regions 70.0%`.
    let breakdown: String

    /// A metric that is nil stays out of the mean.
    init(
        lines: LineSummary, regions: CoverageCount?, branches: CoverageCount?,
        conditions: CoverageCount?
    ) {
        let others = [("regions", regions), ("branches", branches), ("conditions", conditions)]
        let shares =
            [("lines", lines.percent, lines.percentText)]
            + others.compactMap { name, count in
                count.map { count in
                    let share = LineSummary(count: count.total, covered: count.covered)
                    return (name, share.percent, share.percentText)
                }
            }
        let mean = shares.map(\.1).reduce(0, +) / Double(shares.count)
        percent = mean
        let named = shares.map { name, _, text in "\(name) \(text)" }.joined(separator: ", ")
        breakdown = "Overall \(Self.text(of: mean)): \(named)"
    }

    var percentText: String { Self.text(of: percent) }

    func tier(using thresholds: CoverageThresholds = .defaults) -> CoverageTier {
        CoverageTier(percent: percent, thresholds: thresholds)
    }

    private static func text(of percent: Double) -> String {
        String(format: "%.1f%%", percent)
    }
}
