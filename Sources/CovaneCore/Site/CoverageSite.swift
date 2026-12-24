import Foundation

/// Every file of the coverage site built from one export: the index, the stylesheet and
/// a page per source file, plus the job summary. Values only; writing them is the
/// command's job.
public struct CoverageSite: Sendable {
    public struct File: Sendable, Equatable {
        /// Relative to the site's root, such as `coverage/BrowserKit/PathField.swift.html`.
        public let path: String
        public let contents: String
    }

    public let files: [File]
    public let jobSummary: String
    /// The appearance's `seriesWarnings` for the runs the site charts.
    public let seriesWarnings: [String]
    /// How many of the export's files lie outside the sources folder, so aren't reported.
    public let filesOutsideSources: Int

    /// - Parameters:
    ///   - sourceRoots: the absolute folders whose files are reported, each optionally
    ///     assigning all of its files to a module label; pages are named relative to them.
    ///     The export's other files are left out and counted in `filesOutsideSources`.
    ///   - title: the site's name, shown as given in the index heading and page titles.
    ///   - tests: the run's tests; with results, the site gets `tests.html` too.
    ///   - subject: the commit's first message line; shown in headers and `totals.json`.
    ///   - historyPath: the History destination relative to the report root, if available.
    ///   - date: when the report was built; recorded in `totals.json` and shown in the viewer's
    ///     time zone on each page's commit line.
    ///   - baseline: an earlier run's totals; the index and the job summary then show each change.
    ///   - baselineNotice: an optional warning shown when loading the baseline failed.
    ///   - publishedRuns: earlier published runs for the trend; a named baseline is used
    ///     when no published runs are supplied. The current commit replaces its earlier point.
    ///   - readSource: the text of the source file at an absolute path, as it was when
    ///     the tests ran.
    /// - Throws: `CoverageSiteError` when source roots overlap, duplicate relative paths
    ///   collide, no file lies in `sourceRoots`, or one is shorter than its coverage reaches,
    ///   and whatever `readSource` throws.
    public init(
        export: CoverageExport, sourceRoots: [SourceRoot], title: String, tests: TestRun?,
        commit: String?, subject: String? = nil, date: Date, baseline: RunTotals? = nil,
        baselineNotice: String? = nil, historyPath: String? = nil,
        publishedRuns: [RunTotals] = [], timing: TestTiming? = nil,
        appearance: ReportAppearance? = nil,
        incompleteCoverage: Bool = false,
        readSource: (String) throws -> String
    ) throws {
        let results: TestResults? =
            if case .results(let results) = tests { results } else { nil }
        try timing?.validateGroups(in: results)
        let run = ReportHeader(
            commit: commit, subject: subject, date: date, historyPath: historyPath,
            icon: appearance?.icon)
        for i in sourceRoots.indices {
            for j in sourceRoots.indices where j > i {
                if sourceRoots[i].overlaps(sourceRoots[j]) {
                    throw CoverageSiteError.overlappingSourceRoots(
                        first: sourceRoots[i].folder, second: sourceRoots[j].folder)
                }
            }
        }
        var reported: [(file: FileCoverage, relativePath: String)] = []
        var seenRelativePaths: [String: String] = [:]
        for file in export.files {
            guard
                let match = sourceRoots.lazy.compactMap({ root in
                    root.relativePath(for: file.path).map { (file: file, relativePath: $0) }
                }).first
            else { continue }
            if let existing = seenRelativePaths[match.relativePath] {
                throw CoverageSiteError.duplicateRelativePath(
                    path: match.relativePath, first: existing, second: file.path)
            }
            seenRelativePaths[match.relativePath] = file.path
            reported.append(match)
        }
        guard !reported.isEmpty else {
            throw CoverageSiteError.noFilesInSources(folders: sourceRoots.map(\.folder))
        }
        let thresholds = appearance?.thresholds ?? .defaults
        var files: [File] = []
        let hasTestsPage =
            if case .results = tests { true } else { false }
        var totals: [FileTotals] = []
        for item in reported {
            let (page, lines) = try Self.sourcePage(
                of: item.file, relativePath: item.relativePath, title: title,
                hasTestsPage: hasTestsPage, run: run, thresholds: thresholds,
                incompleteCoverage: incompleteCoverage, readSource: readSource
            )
            files.append(File(path: page.sitePath, contents: page.html))
            totals.append(
                FileTotals(
                    relativePath: page.relativePath, lines: LineSummary(lines: lines),
                    regions: item.file.regionCount, branches: item.file.branchCount,
                    conditions: item.file.conditionCount))
        }
        let testGroups: [RunTotals.TestGroup]? =
            if case .results(let results) = tests {
                results.groups.map {
                    RunTotals.TestGroup(
                        label: $0.label, counts: $0.counts,
                        elapsedSeconds: timing?.elapsedSeconds(for: $0.label))
                }
            } else { nil }
        let runTotals = RunTotals(
            commit: commit, subject: subject, date: date, tests: tests?.counts, files: totals,
            hasTestsPage: hasTestsPage, testGroups: testGroups,
            elapsedTestSeconds: timing?.elapsedSeconds, incompleteCoverage: incompleteCoverage)
        let previousRuns = publishedRuns.isEmpty ? baseline.map { [$0] } ?? [] : publishedRuns
        let trendRuns =
            previousRuns.filter { commit == nil || $0.commit != commit } + [runTotals]
        let trend = CoverageTrend(runs: trendRuns)
        files.append(
            File(
                path: IndexPage.sitePath,
                contents: IndexPage(
                    title: title, files: totals, tests: tests, commit: commit, baseline: baseline,
                    baselineNotice: baselineNotice, subject: subject, date: date,
                    historyPath: historyPath, trend: trend, icon: appearance?.icon,
                    thresholds: thresholds, incompleteCoverage: incompleteCoverage
                ).html)
        )
        files.append(
            File(
                path: RunTotals.fileName,
                contents: String(decoding: try runTotals.json(), as: UTF8.self)))
        files.append(
            File(
                path: SiteStylesheet.fileName,
                contents: appearance?.stylesheet ?? SiteStylesheet.contents))
        if case .results(let results) = tests {
            files.append(
                File(
                    path: TestsPage.sitePath,
                    contents: TestsPage(
                        title: title, results: results,
                        baseline: incompleteCoverage ? nil : baseline, run: run, timing: timing
                    ).html))
        }
        self.files = files
        self.seriesWarnings = appearance?.seriesWarnings(for: trendRuns) ?? []
        self.filesOutsideSources = export.files.count - reported.count
        self.jobSummary =
            JobSummary(
                files: totals, tests: tests?.counts, commit: commit, baseline: baseline,
                baselineNotice: baselineNotice, testGroups: testGroups ?? [],
                incompleteCoverage: incompleteCoverage
            ).markdown
    }

    private static func sourcePage(
        of file: FileCoverage, relativePath: String, title: String, hasTestsPage: Bool,
        run: ReportHeader, thresholds: CoverageThresholds, incompleteCoverage: Bool,
        readSource: (String) throws -> String
    ) throws -> (SourcePage, [LineCoverage]) {
        let source = try readSource(file.path)
        let lineCount = SourcePage.lineCount(of: source)
        let coveredLine = file.segments.map(\.line).max() ?? 0
        guard coveredLine <= lineCount else {
            throw CoverageSiteError.sourceChanged(
                path: file.path, sourceLines: lineCount, coveredLine: coveredLine)
        }
        let lines = LineCoverage.lines(from: file.segments, lineCount: lineCount)
        let page = SourcePage(
            relativePath: relativePath, siteTitle: title,
            hasTestsPage: hasTestsPage, source: source, coverage: lines,
            regions: file.regionCount, run: run, thresholds: thresholds,
            incompleteCoverage: incompleteCoverage)
        return (page, lines)
    }
}

public enum CoverageSiteError: Error, Equatable {
    /// The export has no file to report: the sources folders are wrong, or nothing in them
    /// was measured.
    case noFilesInSources(folders: [String])
    /// Two `--sources` folders overlap on disk, so a file's relative path is ambiguous.
    case overlappingSourceRoots(first: String, second: String)
    /// Two files from different `--sources` folders resolve to the same relative path.
    case duplicateRelativePath(path: String, first: String, second: String)
    /// The source has fewer lines than the export's segments reach, so it changed after
    /// the tests ran and the marks would land on the wrong lines. A file that grew can't
    /// be caught this way; the export and the checkout must come from the same build.
    case sourceChanged(path: String, sourceLines: Int, coveredLine: Int)
}
