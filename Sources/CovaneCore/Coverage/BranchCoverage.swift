import Foundation

/// How many branch outcomes or MC/DC conditions a file, module or run has and how many
/// were covered (DECISIONS.md D4).
public struct CoverageCount: Sendable, Equatable {
    public let total: Int
    public let covered: Int

    public init(total: Int, covered: Int) {
        self.total = total
        self.covered = covered
    }

    /// Sums of several counts, such as a module's files.
    init(adding counts: some Sequence<CoverageCount>) {
        var total = 0
        var covered = 0
        for count in counts {
            total += count.total
            covered += count.covered
        }
        self.init(total: total, covered: covered)
    }

    /// The covered share, such as `62.5%`; a count of nothing shows 100%, matching its
    /// tier.
    var percentText: String {
        String(format: "%.1f%%", total == 0 ? 100 : Double(covered) * 100 / Double(total))
    }

    func tier(using thresholds: CoverageThresholds = .defaults) -> CoverageTier {
        CoverageTier(covered: covered, total: total, thresholds: thresholds)
    }
}

/// One branch from `branches` in the export: a decision with two outcomes.
public struct BranchRegion: Sendable, Equatable, Decodable {
    /// Times the true outcome ran.
    public let trueCount: UInt64
    public let falseCount: UInt64

    public init(trueCount: UInt64, falseCount: UInt64) {
        self.trueCount = trueCount
        self.falseCount = falseCount
    }

    /// llvm-cov encodes a branch as `[lineStart, columnStart, lineEnd, columnEnd,
    /// executionCount, falseExecutionCount, fileId, expandedFileId, kind]`.
    public init(from decoder: any Decoder) throws {
        var fields = try decoder.unkeyedContainer()
        for _ in 0..<Self.regionPositionFieldCount { _ = try fields.decode(Int.self) }
        self.init(
            trueCount: try fields.decode(UInt64.self), falseCount: try fields.decode(UInt64.self))
    }

    /// The four line and column fields that open the array.
    private static let regionPositionFieldCount = 4
}

/// One MC/DC decision from `mcdc_records` in the export, with one flag per condition.
public struct ConditionRecord: Sendable, Equatable, Decodable {
    /// True for each condition that has shown it independently changes the decision.
    public let conditionsCovered: [Bool]

    public init(conditionsCovered: [Bool]) {
        self.conditionsCovered = conditionsCovered
    }

    /// llvm-cov encodes a record as nine numbers (the decision's line and column range,
    /// its execution counts, file ids and kind) followed by the array of condition flags.
    public init(from decoder: any Decoder) throws {
        var fields = try decoder.unkeyedContainer()
        for _ in 0..<Self.leadingFieldCount { _ = try fields.decode(UInt64.self) }
        self.init(conditionsCovered: try fields.decode([Bool].self))
    }

    private static let leadingFieldCount = 9
}

extension CoverageCount {
    /// The sum of the counts that exist; nil when none do, so a module of files without
    /// data has none either.
    init?(addingPresent counts: some Sequence<CoverageCount?>) {
        let present = counts.compactMap { $0 }
        guard !present.isEmpty else { return nil }
        self.init(adding: present)
    }
}

extension FileCoverage {
    /// Covered of all branch outcomes (each branch has a true and a false one); nil when
    /// the export holds no branches, as for Swift.
    public var branchCount: CoverageCount? {
        guard !branches.isEmpty else { return nil }
        let covered = branches.reduce(0) { sum, branch in
            sum + (branch.trueCount > 0 ? 1 : 0) + (branch.falseCount > 0 ? 1 : 0)
        }
        return CoverageCount(total: branches.count * Self.outcomesPerBranch, covered: covered)
    }

    /// Covered of all MC/DC conditions; nil when the export holds no MC/DC records.
    public var conditionCount: CoverageCount? {
        guard !conditionRecords.isEmpty else { return nil }
        let flags = conditionRecords.flatMap(\.conditionsCovered)
        return CoverageCount(total: flags.count, covered: flags.count { $0 })
    }

    private static let outcomesPerBranch = 2
}
