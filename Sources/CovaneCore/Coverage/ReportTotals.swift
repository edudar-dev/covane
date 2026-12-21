import Foundation

/// One source file's line totals and where it sits in the report.
public struct FileTotals: Sendable, Equatable {
    /// The file's path below the sources folder, such as `Kit/File.swift`.
    public let relativePath: String
    public let lines: LineSummary
    /// Nil when the export has no region data for the file.
    public let regions: CoverageCount?
    /// Nil when the export has no branch data for the file.
    public let branches: CoverageCount?
    /// Nil when the export has no MC/DC data for the file.
    public let conditions: CoverageCount?

    public init(
        relativePath: String, lines: LineSummary, regions: CoverageCount? = nil,
        branches: CoverageCount? = nil, conditions: CoverageCount? = nil
    ) {
        self.regions = regions
        self.relativePath = relativePath
        self.lines = lines
        self.branches = branches
        self.conditions = conditions
    }

    /// The first path component: the Swift module the file belongs to.
    public var module: String {
        String(relativePath.prefix { $0 != "/" })
    }
}

/// A module's files and their combined line totals.
public struct ModuleTotals: Sendable, Equatable {
    public let name: String
    /// Ordered by path.
    public let files: [FileTotals]
    public let lines: LineSummary
    public let regions: CoverageCount?
    public let branches: CoverageCount?
    public let conditions: CoverageCount?

    /// The files grouped by module, modules ordered by name.
    public static func grouping(_ files: [FileTotals]) -> [ModuleTotals] {
        Dictionary(grouping: files, by: \.module)
            .map { name, files in
                ModuleTotals(
                    name: name, files: files.sorted { $0.relativePath < $1.relativePath },
                    lines: LineSummary(adding: files.map(\.lines)),
                    regions: CoverageCount(addingPresent: files.map(\.regions)),
                    branches: CoverageCount(addingPresent: files.map(\.branches)),
                    conditions: CoverageCount(addingPresent: files.map(\.conditions)))
            }
            .sorted { $0.name < $1.name }
    }
}

/// How a test run ended, from its JUnit results.
/// What the caller knows about the run's tests: only the counts, or every case, which
/// also gives the site a test results page.
public enum TestRun: Sendable, Equatable {
    case counts(TestCounts)
    case results(TestResults)

    public var counts: TestCounts {
        switch self {
        case .counts(let counts): counts
        case .results(let results): results.counts
        }
    }
}

public struct TestCounts: Sendable, Equatable {
    public let total: Int
    public let failed: Int
    public let skipped: Int

    public init(total: Int, failed: Int, skipped: Int) {
        self.total = total
        self.failed = failed
        self.skipped = skipped
    }

    public var passed: Int { total - failed - skipped }

    /// The number of tests with its noun, such as `905 tests` or `1 test`.
    var totalText: String {
        "\(groupingDigits(total)) \(total == 1 ? "test" : "tests")"
    }
}

extension LineSummary {
    /// Sums of several summaries, such as a module's files.
    init(adding summaries: some Sequence<LineSummary>) {
        var count = 0
        var covered = 0
        for summary in summaries {
            count += summary.count
            covered += summary.covered
        }
        self.init(count: count, covered: covered)
    }

    /// The covered share as shown everywhere in the report, such as `92.9%`; a summary
    /// with no code shows 100%, matching its tier.
    var percentText: String {
        String(format: "%.1f%%", percent)
    }

    var percent: Double {
        count == 0 ? 100 : Double(covered) * 100 / Double(count)
    }

    func tier(using thresholds: CoverageThresholds = .defaults) -> CoverageTier {
        CoverageTier(covered: covered, total: count, thresholds: thresholds)
    }
}

/// `number` with commas between groups of three digits, such as `13,126`. Fixed rather
/// than locale-dependent, so CI output doesn't change with the runner's settings.
func groupingDigits(_ number: Int) -> String {
    let digits = Array(String(number.magnitude))
    var grouped = ""
    for (index, digit) in digits.enumerated() {
        if index > 0, (digits.count - index) % 3 == 0 {
            grouped.append(",")
        }
        grouped.append(digit)
    }
    return number < 0 ? "-" + grouped : grouped
}
