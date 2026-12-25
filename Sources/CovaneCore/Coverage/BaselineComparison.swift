import Foundation

/// How a coverage percentage moved since the baseline run (DECISIONS.md D6).
enum CoverageChange: Equatable {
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
    private let baseline: RunTotals
    private let total: RunTotals.Lines
    private let modules: [String: RunTotals.Lines]
    private let files: [String: RunTotals.Lines]
    private let moduleRegions: [String: RunTotals.Lines]
    private let fileRegions: [String: RunTotals.Lines]
    private let folders: [String: RunTotals.Lines]
    private let folderRegions: [String: RunTotals.Lines]

    init(baseline: RunTotals) {
        self.baseline = baseline
        total = baseline.lines
        modules = Dictionary(uniqueKeysWithValues: baseline.modules.map { ($0.name, $0.lines) })
        let baselineFiles = baseline.modules.flatMap(\.files)
        files = Dictionary(
            uniqueKeysWithValues: baselineFiles.map { ($0.path, $0.lines) })
        moduleRegions = Dictionary(
            uniqueKeysWithValues: baseline.modules.compactMap { module in
                module.regions.map { (module.name, $0) }
            })
        fileRegions = Dictionary(
            uniqueKeysWithValues: baselineFiles.compactMap { file in
                file.regions.map { (file.path, $0) }
            })
        var folderLines: [String: (covered: Int, total: Int)] = [:]
        var folderRegionTotals: [String: (covered: Int, total: Int)] = [:]
        for file in baselineFiles {
            for folder in Self.ancestorFolders(of: file.path) {
                let current = folderLines[folder, default: (0, 0)]
                folderLines[folder] = (
                    current.covered + file.lines.covered, current.total + file.lines.total
                )
                if let regions = file.regions {
                    let currentRegions = folderRegionTotals[folder, default: (0, 0)]
                    folderRegionTotals[folder] = (
                        currentRegions.covered + regions.covered,
                        currentRegions.total + regions.total
                    )
                }
            }
        }
        folders = folderLines.mapValues { RunTotals.Lines(covered: $0.covered, total: $0.total) }
        folderRegions = folderRegionTotals.mapValues {
            RunTotals.Lines(covered: $0.covered, total: $0.total)
        }
    }

    /// The whole run's line coverage, which the baseline always has, so never `.new`.
    func changeOfTotal(now: LineSummary) -> CoverageChange {
        Self.change(from: total, to: now)
    }

    func change(ofModule name: String, now: LineSummary) -> CoverageChange {
        Self.change(from: modules[name], to: now)
    }

    /// - Parameter path: folder path below the sources folder, such as `App/UI`.
    func change(ofFolder path: String, now: LineSummary) -> CoverageChange {
        Self.change(from: modules[path] ?? folders[path], to: now)
    }

    /// - Parameter path: below the sources folder, as in `FileTotals.relativePath`.
    func change(ofFile path: String, now: LineSummary) -> CoverageChange {
        Self.change(from: files[path], to: now)
    }

    /// The change in the number of uncovered lines across the run.
    func missedLineChange(now: LineSummary) -> Int {
        (now.count - now.covered) - (total.total - total.covered)
    }

    /// The change in the number of uncovered regions across the run; nil when the
    /// baseline recorded none.
    func missedRegionChange(now: CoverageCount) -> Int? {
        baseline.regions.map { before in
            (now.total - now.covered) - (before.total - before.covered)
        }
    }

    /// Files whose relative paths were absent from the baseline.
    func newFileCount(in current: [FileTotals]) -> Int {
        current.filter { files[$0.relativePath] == nil }.count
    }

    func regionChange(now: CoverageCount) -> CoverageChange {
        Self.change(
            from: baseline.regions, to: LineSummary(count: now.total, covered: now.covered))
    }

    func regionChange(ofModule name: String, now: CoverageCount) -> CoverageChange {
        Self.change(
            from: moduleRegions[name], to: LineSummary(count: now.total, covered: now.covered))
    }

    /// - Parameter path: folder path below the sources folder, such as `App/UI`.
    func regionChange(ofFolder path: String, now: CoverageCount) -> CoverageChange {
        Self.change(
            from: moduleRegions[path] ?? folderRegions[path],
            to: LineSummary(count: now.total, covered: now.covered))
    }

    /// - Parameter path: below the sources folder, as in `FileTotals.relativePath`.
    func regionChange(ofFile path: String, now: CoverageCount) -> CoverageChange {
        Self.change(
            from: fileRegions[path], to: LineSummary(count: now.total, covered: now.covered))
    }

    func branchChange(now: CoverageCount) -> CoverageChange {
        Self.change(
            from: baseline.branches, to: LineSummary(count: now.total, covered: now.covered))
    }

    func conditionChange(now: CoverageCount) -> CoverageChange {
        Self.change(
            from: baseline.conditions, to: LineSummary(count: now.total, covered: now.covered))
    }

    private static func change(from before: RunTotals.Lines?, to now: LineSummary) -> CoverageChange
    {
        guard let before else { return .new }
        return .points(
            now.percent - LineSummary(count: before.total, covered: before.covered).percent)
    }

    private static func ancestorFolders(of path: String) -> [String] {
        let parts = path.split(separator: "/").dropLast()
        var result: [String] = []
        var prefix = ""
        for part in parts {
            prefix = prefix.isEmpty ? String(part) : "\(prefix)/\(part)"
            result.append(prefix)
        }
        return result
    }
}
