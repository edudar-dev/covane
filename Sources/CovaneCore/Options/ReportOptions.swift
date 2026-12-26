/// What the `covane` command was asked to do, read from its arguments.
public struct ReportOptions: Sendable, Equatable {
    public static let usage = """
        usage: covane --output <site folder>
                      [--export <llvm-cov export.json> [--coverage-status complete|incomplete] | --package-path <folder>]
                      [--save-export <export.json>]
                      [--sources <[label=]folder>]... [--summary <summary.md>]
                      [--title <text>] [--commit <sha>] [--subject <text>]
                      [--baseline <totals.json> | --pages-ref <name|ref> | --pages-branch <name|ref> | --published <folder|url>]
                      [--remote <name>]
                      [--junit <[label=]file|folder>]... [--test-timing <file.json>]...
                      | [--tests <n> --failed <n> --skipped <n>]
        \(ReportAppearance.usage)
        """

    /// The `llvm-cov export` to report; nil makes one for the SwiftPM package in the
    /// current folder or `--package-path` (D2).
    public let exportPath: String?
    /// Where to write the generated `llvm-cov export` JSON when `--export` is omitted.
    public let saveExportPath: String?
    /// Whether an `--export` file reflects complete or recovered partial coverage.
    public let coverageStatus: CoverageStatus?
    /// The SwiftPM package folder to inspect when `--export` is omitted; nil uses the
    /// current folder (D2).
    public let packagePath: String?
    /// The folders whose files are reported; files in the export from elsewhere are left out.
    public let sourceRoots: [SourceRoot]
    public let outputFolder: String
    /// Where to write the job summary's Markdown; nil writes none.
    public let summaryPath: String?
    /// The site's name, in the index page's heading and every page's title.
    public let title: String
    /// Nil to take the repository's current commit, if there is one.
    public let commit: String?
    /// The commit's first message line, recorded in `totals.json` for the history page;
    /// nil to take the current commit's.
    public let subject: String?
    /// A previous run's `totals.json` to compare with; nil compares with nothing.
    public let baselinePath: String?
    /// The Git ref whose newest run with coverage is the baseline (D6); nil reads none.
    public let pagesRef: GitRef?
    /// A local folder or cloud object-storage source of published runs for the baseline;
    /// nil reads none.
    public let publishedSource: PublishDestination?
    /// The Git remote to read `pagesRef` from; defaults to `"origin"`.
    public let remote: String
    public let tests: TestCounts?
    /// JUnit files and folders in argument order, with optional labels removed.
    public var junitPaths: [String] { junitInputs.map(\.path) }
    public let junitInputs: [JUnitInput]
    /// Runner-measured elapsed interval files in JSON; empty when none were supplied.
    public let testTimingPaths: [String]

    /// - Throws: `ReportOptionsError`, `GitRefError`, or `PublishDestinationError` for an
    ///   unknown option, an option without its value, a missing required option,
    ///   conflicting options, an invalid ref or destination, a count that isn't a whole
    ///   number, only some of the three test counts, or JUnit files together with test
    ///   counts.
    public init(arguments: [String]) throws {
        var values: [String: String] = [:]
        var junitPaths: [String] = []
        var sourceValues: [String] = []
        var timingPaths: [String] = []
        var index = arguments.startIndex
        while index < arguments.endIndex {
            let option = arguments[index]
            guard Self.options.contains(option) else {
                throw ReportOptionsError.unknownOption(option)
            }
            guard index + 1 < arguments.endIndex else {
                throw ReportOptionsError.missingValue(option: option)
            }
            if option == "--junit" {
                junitPaths.append(arguments[index + 1])
            } else if option == "--sources" {
                sourceValues.append(arguments[index + 1])
            } else if option == "--test-timing" {
                timingPaths.append(arguments[index + 1])
            } else {
                values[option] = arguments[index + 1]
            }
            index += 2
        }
        func required(_ option: String) throws -> String {
            guard let value = values[option] else { throw ReportOptionsError.missingOption(option) }
            return value
        }
        exportPath = values["--export"]
        saveExportPath = values["--save-export"]
        guard exportPath == nil || saveExportPath == nil else {
            throw ReportOptionsError.saveExportWithExport
        }
        if let rawStatus = values["--coverage-status"] {
            guard exportPath != nil else {
                throw ReportOptionsError.coverageStatusWithoutExport
            }
            guard let parsedStatus = CoverageStatus(rawValue: rawStatus) else {
                throw ReportOptionsError.invalidCoverageStatus(rawStatus)
            }
            coverageStatus = parsedStatus
        } else {
            coverageStatus = nil
        }
        packagePath = values["--package-path"]
        guard exportPath == nil || packagePath == nil else {
            throw ReportOptionsError.exportWithPackagePath
        }
        if sourceValues.isEmpty {
            sourceRoots = [SourceRoot(folder: Self.defaultSourcesRoot(forPackagePath: packagePath))]
        } else {
            sourceRoots = try sourceValues.map(SourceRoot.init)
        }
        outputFolder = try required("--output")
        summaryPath = values["--summary"]
        title = values["--title"] ?? Self.defaultTitle
        commit = values["--commit"]
        subject = values["--subject"]
        baselinePath = values["--baseline"]
        let pagesBranch = values["--pages-branch"]
        let pagesRefValue = values["--pages-ref"]
        guard pagesBranch == nil || pagesRefValue == nil else {
            throw ReportOptionsError.pagesBranchWithPagesRef
        }
        pagesRef = try (pagesRefValue ?? pagesBranch).map(GitRef.init)
        publishedSource = try values["--published"].map(PublishDestination.init(parsing:))
        if values["--remote"] != nil, pagesRef == nil {
            throw ReportOptionsError.remoteWithoutPagesRef
        }
        remote = values["--remote"] ?? Self.defaultRemote
        if baselinePath != nil, pagesBranch != nil {
            throw ReportOptionsError.baselineWithPagesBranch
        }
        let baselineSourceCount =
            (baselinePath == nil ? 0 : 1) + (pagesRef == nil ? 0 : 1)
            + (publishedSource == nil ? 0 : 1)
        guard baselineSourceCount <= 1 else {
            throw ReportOptionsError.conflictingBaselineSources
        }
        tests = try Self.testCounts(from: values)
        guard junitPaths.isEmpty || tests == nil else {
            throw ReportOptionsError.junitWithTestCounts
        }
        testTimingPaths = timingPaths
        self.junitInputs = try junitPaths.map(JUnitInput.init)
    }

    public static let defaultTitle = "Coverage"
    public static let defaultSourcesRoot = "Sources"
    public static let defaultRemote = "origin"

    private static let options: Set = [
        "--test-timing", "--save-export", "--coverage-status",
        "--export", "--package-path", "--sources", "--output", "--summary", "--title", "--commit",
        "--subject", "--tests", "--failed", "--junit", "--skipped", "--baseline", "--pages-branch",
        "--pages-ref", "--published", "--remote",
    ]

    private static func defaultSourcesRoot(forPackagePath packagePath: String?) -> String {
        guard let packagePath, !packagePath.isEmpty else { return defaultSourcesRoot }
        if packagePath == "/" { return "/\(defaultSourcesRoot)" }
        let trimmed = packagePath.hasSuffix("/") ? String(packagePath.dropLast()) : packagePath
        return "\(trimmed)/\(defaultSourcesRoot)"
    }

    private static func testCounts(from values: [String: String]) throws -> TestCounts? {
        let counts = try ["--tests", "--failed", "--skipped"].map { option in
            try values[option].map { value in
                guard let count = Int(value), count >= 0 else {
                    throw ReportOptionsError.notACount(option: option, value: value)
                }
                return count
            }
        }
        if counts.allSatisfy({ $0 == nil }) {
            return nil
        }
        guard let total = counts[0], let failed = counts[1], let skipped = counts[2] else {
            throw ReportOptionsError.partialTestCounts
        }
        return TestCounts(total: total, failed: failed, skipped: skipped)
    }
}

public enum ReportOptionsError: Error, Equatable {
    case invalidRunURL(String)
    case invalidJUnitInput(String)
    case invalidSourceRoot(String)
    case unknownOption(String)
    case missingValue(option: String)
    case missingOption(String)
    case notACount(option: String, value: String)
    /// `--tests`, `--failed` and `--skipped` come together or not at all.
    case partialTestCounts
    /// JUnit files carry the counts, so the two can't both be given.
    case junitWithTestCounts
    /// Two baselines were named; the command won't guess which one is meant.
    case baselineWithPagesBranch
    /// `--pages-branch` and `--pages-ref` are aliases and cannot both be passed.
    case pagesBranchWithPagesRef
    /// More than one baseline source was given (`--baseline`, `--pages-branch`/`--pages-ref`,
    /// or `--published`).
    case conflictingBaselineSources
    /// `--remote` only applies when `--pages-branch` or `--pages-ref` is set.
    case remoteWithoutPagesRef
    /// `covane publish` requires `--pages-ref`/`--pages-branch`, `--output`, or both.
    case missingPublishTarget
    /// `--export` supplies a finished export; `--package-path` asks Covane to make one.
    case exportWithPackagePath
    /// `--save-export` writes an export generated by Covane, so it cannot be combined with `--export`.
    case saveExportWithExport
    /// `--coverage-status` describes an `--export` file and cannot be used without `--export`.
    case coverageStatusWithoutExport
    case invalidCoverageStatus(String)
    case notAnOutcome(option: String, value: String)
    case notPositive(option: String, value: String)
    /// `covane record` needs `-- <command> [args...]`.
    case missingCommand
}

extension ReportOptionsError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .invalidRunURL(let value): "--run-url needs an http or https URL, not \"\(value)\"."
        case .invalidJUnitInput(let value):
            "--junit takes [label=]file or [label=]folder, not \"\(value)\"."
        case .invalidSourceRoot(let value):
            "--sources takes [label=]folder, not \"\(value)\"."
        case .unknownOption(let option): "Unknown option \(option)."
        case .missingValue(let option): "\(option) needs a value."
        case .missingOption(let option): "\(option) is required."
        case .notACount(let option, let value): "\(option) takes a whole number, not \"\(value)\"."
        case .partialTestCounts: "--tests, --failed and --skipped go together."
        case .junitWithTestCounts: "--junit replaces --tests, --failed and --skipped."
        case .baselineWithPagesBranch: "--baseline and --pages-branch both name a baseline."
        case .pagesBranchWithPagesRef: "--pages-branch and --pages-ref cannot be used together."
        case .conflictingBaselineSources:
            "Only one of --baseline, --pages-branch, --pages-ref, or --published can be used."
        case .remoteWithoutPagesRef: "--remote requires --pages-branch or --pages-ref."
        case .missingPublishTarget: "--pages-ref, --pages-branch, or --output is required."
        case .exportWithPackagePath: "--export and --package-path cannot be used together."
        case .saveExportWithExport: "--save-export cannot be used with --export."
        case .coverageStatusWithoutExport: "--coverage-status requires --export."
        case .invalidCoverageStatus(let value):
            "--coverage-status takes complete or incomplete, not \"\(value)\"."
        case .notAnOutcome(let option, let value):
            "\(option) takes success, failure, skipped or cancelled, not \"\(value)\"."
        case .notPositive(let option, let value):
            "\(option) takes a whole number of at least 1, not \"\(value)\"."
        case .missingCommand:
            "-- <command> [args...] is required."
        }
    }
}

extension RunTotalsError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .unsupportedVersion(let version):
            "Unsupported totals.json format version \(version); this Covane reads version "
                + "\(RunTotals.currentFormatVersion)."
        case .noCoverage(let reason):
            "The run has no coverage (\(reason)), so there is nothing to compare with."
        case .incompleteCoverage:
            "The run has incomplete coverage from a failed test run, so it cannot be used as a baseline."
        }
    }
}

extension CoverageSiteError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .noFilesInSources(let folders):
            if folders.count == 1 {
                "No file in the export is inside the sources folder \(folders[0])."
            } else {
                "No file in the export is inside the sources folders \(folders.joined(separator: ", "))."
            }
        case .overlappingSourceRoots(let first, let second):
            "Source folders \(first) and \(second) overlap."
        case .duplicateRelativePath(let path, let first, let second):
            "Multiple source files map to \(path): \(first) and \(second)."
        case .sourceChanged(let path, let sourceLines, let coveredLine):
            "\(path) has \(sourceLines) lines but its coverage reaches line \(coveredLine): "
                + "the export and the sources come from different builds."
        }
    }
}

extension TestResultsError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .malformedXML(let line, let column):
            "Not well-formed XML (line \(line), column \(column))."
        case .notJUnit(let root): "Not JUnit XML: the root element is <\(root)>."
        }
    }
}

extension CoverageExportError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .unsupportedFormat(let type, let version):
            "Not an llvm-cov export of format 2 or 3 (type \(type), version \(version))."
        case .unexpectedDataCount(let count):
            "Expected one export in the file, found \(count)."
        }
    }
}

/// Whether an external `llvm-cov export` reflects complete or recovered partial coverage.
public enum CoverageStatus: String, Sendable, Equatable, CaseIterable {
    case complete, incomplete
}

/// One JUnit file or folder of them, optionally assigned to a named test group.
public struct JUnitInput: Sendable, Equatable {
    public let label: String?
    public let path: String

    init(label: String?, path: String) {
        self.label = label
        self.path = path
    }

    /// - Throws: `ReportOptionsError.invalidJUnitInput` for an empty label or path.
    public init(_ value: String) throws {
        let parts = value.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        guard let file = parts.last, !file.isEmpty,
            parts.count == 1 || !parts[0].isEmpty
        else { throw ReportOptionsError.invalidJUnitInput(value) }
        label = parts.count == 2 ? String(parts[0]) : nil
        path = String(file)
    }
}
