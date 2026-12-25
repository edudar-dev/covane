import Foundation

/// The numbers of one run, kept as `totals.json` beside `index.html` so a later run can
/// compare itself with this one (DECISIONS.md D5).
public struct RunTotals: Sendable, Equatable, Codable {
    /// Covered and total lines of a module or file, as written to the file.
    public struct Lines: Sendable, Equatable, Codable {
        public let covered: Int
        public let total: Int

        public init(covered: Int, total: Int) {
            self.covered = covered
            self.total = total
        }

        init(_ summary: LineSummary) {
            self.init(covered: summary.covered, total: summary.count)
        }

        init?(_ count: CoverageCount?) {
            guard let count else { return nil }
            self.init(covered: count.covered, total: count.total)
        }
    }

    public struct File: Sendable, Equatable, Codable {
        /// Below the sources folder, as in `FileTotals.relativePath`.
        public let path: String
        public let lines: Lines
        /// Nil when the export had no region data; added after version 1 shipped.
        public let regions: Lines?
        /// Nil when the export had no branch data; added after version 1 shipped.
        public let branches: Lines?
        public let conditions: Lines?
    }

    public struct Module: Sendable, Equatable, Codable {
        public let name: String
        public let lines: Lines
        public let regions: Lines?
        public let branches: Lines?
        public let conditions: Lines?
        public let files: [File]
    }

    public struct TestGroup: Sendable, Equatable, Codable {
        public let label: String?
        public let counts: TestCounts
        /// Legacy sum of case durations; never used as measured elapsed time.
        public let seconds: Double?
        public let elapsedSeconds: Double?

        public init(
            label: String?, counts: TestCounts, seconds: Double? = nil,
            elapsedSeconds: Double? = nil
        ) {
            self.label = label
            self.counts = counts
            self.seconds = seconds
            self.elapsedSeconds = elapsedSeconds
        }
    }

    /// Counts by test group; absent in older version 1 files and count-only runs.
    public let testGroups: [TestGroup]?
    /// Measured elapsed time for all test groups together; absent from older totals.
    public let elapsedTestSeconds: Double?

    /// The file name, beside `index.html`.
    public static let fileName = "totals.json"
    /// Raised when a field changes meaning or goes away; adding a field keeps it.
    public static let currentFormatVersion = 1

    public let formatVersion: Int
    /// Nil when the run was not given a commit.
    public let commit: String?
    /// The commit's first message line; nil when the run was not given one. Added after
    /// version 1 shipped, so older files lack it.
    public let subject: String?
    /// When the report was built, to the second.
    public let date: Date
    /// Nil when the run had no test counts.
    public let tests: TestCounts?
    /// Whether this run wrote tests.html; absent in older version 1 files.
    public let hasTestsPage: Bool?
    public let lines: Lines
    /// Regions; nil when the export had none, and in files written before they were
    /// recorded.
    public let regions: Lines?
    /// Branch outcomes and MC/DC conditions; nil when the export had none.
    public let branches: Lines?
    public let conditions: Lines?
    /// Ordered by name; each module's files ordered by path.
    public let modules: [Module]
    /// Why the run has no coverage; nil for a run with coverage. Then `lines` is zero of
    /// zero and there are no modules. Added after version 1 shipped.
    public let unavailable: String?
    /// True when coverage was recovered from raw profiles after a test failure; nil for
    /// complete runs and older version 1 files. Added after version 1 shipped.
    public let incompleteCoverage: Bool?

    /// Whether the run has complete coverage and can serve as a baseline or badge source.
    public var hasCompleteCoverage: Bool { unavailable == nil && incompleteCoverage != true }

    /// Whether the run has coverage data (complete or partial).
    public var hasCoverage: Bool { unavailable == nil }

    /// Whether the run wrote a tests page with at least one recorded test case.
    public var hasTestResults: Bool { hasTestsPage == true && (tests?.total ?? 0) > 0 }

    public init(
        commit: String?, subject: String? = nil, date: Date, tests: TestCounts?,
        files: [FileTotals], unavailable: String? = nil, hasTestsPage: Bool? = nil,
        testGroups: [TestGroup]? = nil, elapsedTestSeconds: Double? = nil,
        incompleteCoverage: Bool = false
    ) {
        let modules = ModuleTotals.grouping(files)
        self.formatVersion = Self.currentFormatVersion
        self.commit = commit
        self.subject = subject
        self.date = date
        self.testGroups = testGroups
        self.elapsedTestSeconds = elapsedTestSeconds
        self.tests = tests
        self.hasTestsPage = hasTestsPage
        self.lines = Lines(LineSummary(adding: files.map(\.lines)))
        self.regions = Lines(CoverageCount(addingPresent: files.map(\.regions)))
        self.branches = Lines(CoverageCount(addingPresent: files.map(\.branches)))
        self.conditions = Lines(CoverageCount(addingPresent: files.map(\.conditions)))
        self.unavailable = unavailable
        self.incompleteCoverage = incompleteCoverage ? true : nil
        self.modules = modules.map { module in
            Module(
                name: module.name, lines: Lines(module.lines), regions: Lines(module.regions),
                branches: Lines(module.branches),
                conditions: Lines(module.conditions),
                files: module.files.map {
                    File(
                        path: $0.relativePath, lines: Lines($0.lines), regions: Lines($0.regions),
                        branches: Lines($0.branches), conditions: Lines($0.conditions))
                })
        }
    }

    /// A run whose tests failed or whose profile data is missing: it records only when
    /// it was built and why it has no numbers.
    public init(unavailableBecause reason: String, commit: String?, subject: String?, date: Date) {
        self.init(
            commit: commit, subject: subject, date: date, tests: nil, files: [],
            unavailable: reason)
    }

    /// For readers that compare with this run.
    /// - Throws: `RunTotalsError.noCoverage` when the run has no coverage, or
    ///   `RunTotalsError.incompleteCoverage` when its coverage was recovered after a failure.
    public func requireCoverage() throws {
        if let unavailable { throw RunTotalsError.noCoverage(reason: unavailable) }
        if incompleteCoverage == true { throw RunTotalsError.incompleteCoverage }
    }

    /// The file's text: pretty-printed with sorted keys, so equal runs give equal bytes.
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    /// - Throws: `RunTotalsError.unsupportedVersion` when the file's `formatVersion` is
    ///   not the current one, and `DecodingError` when it is malformed.
    public init(json: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let totals = try decoder.decode(Self.self, from: json)
        guard totals.formatVersion == Self.currentFormatVersion else {
            throw RunTotalsError.unsupportedVersion(totals.formatVersion)
        }
        self = totals
    }
}

public enum RunTotalsError: Error, Equatable {
    case unsupportedVersion(Int)
    /// The run has no coverage, so there is nothing to compare with.
    case noCoverage(reason: String)
    /// The run's coverage came from raw profiles after a test failure, so it cannot be
    /// compared against.
    case incompleteCoverage
}

extension TestCounts: Codable {
    private enum CodingKeys: String, CodingKey {
        case total, failed, skipped
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            total: try values.decode(Int.self, forKey: .total),
            failed: try values.decode(Int.self, forKey: .failed),
            skipped: try values.decode(Int.self, forKey: .skipped))
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(total, forKey: .total)
        try values.encode(failed, forKey: .failed)
        try values.encode(skipped, forKey: .skipped)
    }
}
