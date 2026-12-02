// covane: writes the coverage site and the job summary for one llvm-cov export.
// The logic lives in the CovaneCore library; this file only reads and writes files.
// Exit status: 0 on success, 64 (EX_USAGE) for bad arguments, 1 for anything else.
// Files already in the output folder are overwritten, never deleted.

import CovaneCore
import Foundation

func fail(_ message: String, status: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(status)
}

/// Our own errors say what went wrong in a sentence; Foundation's carry it in
/// `localizedDescription`.
func message(for error: any Error) -> String {
    switch error {
    case let error as CoverageSiteError: error.description
    case let error as CoverageExportError: error.description
    case let error as TestResultsError: error.description
    default: error.localizedDescription
    }
}

/// `covane history`: reads every `<commit>/totals.json` under the runs folder and writes
/// the page that lists them. Stops with a message naming the folder at fault.
func writeHistory(arguments: [String]) -> Never {
    let options: HistoryOptions
    do {
        options = try HistoryOptions(arguments: arguments)
    } catch {
        fail("covane history: \(error)\n\(HistoryOptions.usage)", status: 64)
    }
    let runsFolder = URL(fileURLWithPath: options.runsFolder)
    let folders: [URL]
    do {
        folders = try FileManager.default.contentsOfDirectory(
            at: runsFolder, includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    } catch {
        fail(
            "covane history: cannot read the runs folder \(options.runsFolder): "
                + error.localizedDescription, status: 1)
    }
    let runs = folders.map { folder in
        let file = folder.appendingPathComponent(RunTotals.fileName)
        do {
            return HistoryRun(
                folder: folder.lastPathComponent,
                totals: try RunTotals(json: Data(contentsOf: file)))
        } catch let error as RunTotalsError {
            fail("covane history: \(file.path): \(error)", status: 1)
        } catch {
            fail(
                "covane history: \(file.path) is missing or is not a Covane totals.json.",
                status: 1)
        }
    }
    do {
        let page = try HistoryPage(title: options.title, runs: runs)
        let output = URL(fileURLWithPath: options.outputPath)
        try FileManager.default.createDirectory(
            at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(page.html.utf8).write(to: output)
        try Data(SiteStylesheet.contents.utf8).write(
            to: output.deletingLastPathComponent().appendingPathComponent(
                HistoryPage.stylesheetPath))
        print("Wrote the history of \(runs.count) runs to \(options.outputPath)")
        exit(0)
    } catch HistoryPageError.noRuns {
        fail("covane history: no <commit>/totals.json folders in \(options.runsFolder).", status: 1)
    } catch {
        fail("covane history: \(message(for: error))", status: 1)
    }
}

/// `covane unavailable`: writes the page, `totals.json` and stylesheet of a run that has
/// no coverage.
func writeUnavailable(arguments: [String]) -> Never {
    let options: UnavailableOptions
    do {
        options = try UnavailableOptions(arguments: arguments)
    } catch {
        fail("covane unavailable: \(error)\n\(UnavailableOptions.usage)", status: 64)
    }
    do {
        let site = try UnavailableSite(
            title: options.title, reason: options.reason, commit: options.commit,
            subject: options.subject, date: Date())
        try write(site.files, to: URL(fileURLWithPath: options.outputFolder))
        print("Wrote \(site.files.count) files to \(options.outputFolder)")
        exit(0)
    } catch {
        fail("covane unavailable: \(message(for: error))", status: 1)
    }
}

/// Writes each file below the folder, creating folders as needed; files already there
/// are overwritten.
func write(_ files: [CoverageSite.File], to folder: URL) throws {
    for file in files {
        let url = folder.appendingPathComponent(file.path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(file.contents.utf8).write(to: url)
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())
if arguments.first == HistoryOptions.commandWord {
    writeHistory(arguments: Array(arguments.dropFirst()))
}

if arguments.first == UnavailableOptions.commandWord {
    writeUnavailable(arguments: Array(arguments.dropFirst()))
}

let options: ReportOptions
do {
    options = try ReportOptions(arguments: arguments)
} catch {
    fail("covane: \(error)\n\(ReportOptions.usage)", status: 64)
}

/// The run's tests as the options give them: JUnit files read and merged, or the counts.
func testRun(_ options: ReportOptions) throws -> TestRun? {
    guard !options.junitPaths.isEmpty else {
        return options.tests.map(TestRun.counts)
    }
    let results = try options.junitPaths.map { path in
        do {
            return try TestResults(junitXML: Data(contentsOf: URL(fileURLWithPath: path)))
        } catch let error as TestResultsError {
            fail("covane: \(path): \(error)", status: 1)
        }
    }
    return .results(TestResults(merging: results))
}

/// The newest run with coverage on the branch (D6). Unlike a named file, a run found by
/// looking is optional: what can't be read is noted on stderr and the report goes on.
func pagesBranchBaseline(_ branch: String) -> RunTotals? {
    let note = { (text: String) in
        FileHandle.standardError.write(Data("covane: note: \(text)\n".utf8))
    }
    let runs = PagesBranch(name: branch, note: note).runs()
    let baseline = RunTotals.baseline(among: runs)
    if baseline == nil && !runs.isEmpty {
        note("branch \(branch) has no run with coverage, so no baseline")
    }
    return baseline
}

/// The earlier run to compare with; stops the command when it can't be used, since a
/// report silently built without its deltas would mislead.
func baseline(_ options: ReportOptions) throws -> RunTotals? {
    if let branch = options.pagesBranch {
        return pagesBranchBaseline(branch)
    }
    guard let path = options.baselinePath else { return nil }
    let json: Data
    do {
        json = try Data(contentsOf: URL(fileURLWithPath: path))
    } catch {
        fail("covane: cannot read baseline \(path): \(error.localizedDescription)", status: 1)
    }
    do {
        let totals = try RunTotals(json: json)
        try totals.requireCoverage()
        return totals
    } catch let error as RunTotalsError {
        fail("covane: baseline \(path): \(error)", status: 1)
    } catch {
        fail("covane: baseline \(path) is not a Covane totals.json.", status: 1)
    }
}

do {
    let export = try CoverageExport(
        json: Data(contentsOf: URL(fileURLWithPath: options.exportPath)))
    let site = try CoverageSite(
        export: export,
        sourcesRoot: URL(fileURLWithPath: options.sourcesRoot).standardizedFileURL.path,
        title: options.title, tests: testRun(options), commit: options.commit,
        subject: options.subject, date: Date(), baseline: baseline(options)
    ) { path in
        try String(contentsOfFile: path, encoding: .utf8)
    }
    let output = URL(fileURLWithPath: options.outputFolder)
    try write(site.files, to: output)
    if let summaryPath = options.summaryPath {
        try Data(site.jobSummary.utf8).write(to: URL(fileURLWithPath: summaryPath))
    }
    print("Wrote \(site.files.count) files to \(options.outputFolder)")
} catch {
    fail("covane: \(message(for: error))", status: 1)
}
