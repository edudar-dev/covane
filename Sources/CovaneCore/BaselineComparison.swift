import Foundation

/// How a module's or file's line coverage moved since the baseline run (DESIGN.md D6).
enum LineChange: Equatable {
    /// Not in the baseline.
    case new
    /// Percentage points gained (positive) or lost (negative).
    case points(Double)

    /// What the table shows: `new`, or points to one decimal with a sign, such as `+0.4`.
    /// A move that rounds to nothing shows `0.0`.
    var text: String {
        switch self {
        case .new: "new"
        case .points: roundedPoints == 0 ? "0.0" : String(format: "%+.1f", roundedPoints)
        }
    }

    /// The style the table gives the change: `new`, `up`, `down` or `flat`.
    var styleName: String {
        switch self {
        case .new: "new"
        case .points: roundedPoints > 0 ? "up" : roundedPoints < 0 ? "down" : "flat"
        }
    }

    private var roundedPoints: Double {
        guard case .points(let points) = self else { return 0 }
        return (points * 10).rounded() / 10
    }
}

/// The current run's modules and files set against an earlier run's `totals.json`.
struct BaselineComparison {
    private let total: RunTotals.Lines
    private let modules: [String: RunTotals.Lines]
    private let files: [String: RunTotals.Lines]

    init(baseline: RunTotals) {
        total = baseline.lines
        modules = Dictionary(uniqueKeysWithValues: baseline.modules.map { ($0.name, $0.lines) })
        files = Dictionary(
            uniqueKeysWithValues: baseline.modules.flatMap(\.files).map { ($0.path, $0.lines) })
    }

    /// The whole run's line coverage, which the baseline always has, so never `.new`.
    func changeOfTotal(now: LineSummary) -> LineChange {
        Self.change(from: total, to: now)
    }

    func change(ofModule name: String, now: LineSummary) -> LineChange {
        Self.change(from: modules[name], to: now)
    }

    /// - Parameter path: below the sources folder, as in `FileTotals.relativePath`.
    func change(ofFile path: String, now: LineSummary) -> LineChange {
        Self.change(from: files[path], to: now)
    }

    private static func change(from before: RunTotals.Lines?, to now: LineSummary) -> LineChange {
        guard let before else { return .new }
        return .points(
            now.percent - LineSummary(count: before.total, covered: before.covered).percent)
    }
}
