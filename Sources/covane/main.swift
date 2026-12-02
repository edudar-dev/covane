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

let options: ReportOptions
do {
    options = try ReportOptions(arguments: Array(CommandLine.arguments.dropFirst()))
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

/// The earlier run to compare with; stops the command when it can't be used, since a
/// report silently built without its deltas would mislead.
func baseline(_ options: ReportOptions) throws -> RunTotals? {
    guard let path = options.baselinePath else { return nil }
    let json: Data
    do {
        json = try Data(contentsOf: URL(fileURLWithPath: path))
    } catch {
        fail("covane: cannot read baseline \(path): \(error.localizedDescription)", status: 1)
    }
    do {
        return try RunTotals(json: json)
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
    for file in site.files {
        let url = output.appendingPathComponent(file.path)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(file.contents.utf8).write(to: url)
    }
    if let summaryPath = options.summaryPath {
        try Data(site.jobSummary.utf8).write(to: URL(fileURLWithPath: summaryPath))
    }
    print("Wrote \(site.files.count) files to \(options.outputFolder)")
} catch {
    fail("covane: \(message(for: error))", status: 1)
}
