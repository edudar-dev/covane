// covane: writes the coverage site and the job summary for one llvm-cov export.
// The logic lives in the CovaneCore library; this file only reads and writes files.
// Exit status: 0 on success, 64 (EX_USAGE) for bad arguments, 1 for anything else.
// Files already in the output folder are overwritten, never deleted.

import CovaneCore
import Foundation

func fail(_ message: String, status: Int32) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exitProcess(status)
}

/// Our own errors say what went wrong in a sentence; Foundation's carry it in
/// `localizedDescription`.
func message(for error: any Error) -> String {
    switch error {
    case let error as CoverageSiteError: error.description
    case let error as CoverageExportError: error.description
    case let error as TestResultsError: error.description
    case let error as TestTimingError: error.description
    case let error as JUnitFolderError: error.description
    case let error as PublishError: error.description
    case let error as GitError: error.description
    case let error as SwiftPMExportError: error.description
    case let error as ProgramError: error.description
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
    do {
        let runs = try readRuns(in: URL(fileURLWithPath: options.runsFolder))
        try writeHistoryPage(
            title: options.title, runs: runs, to: URL(fileURLWithPath: options.outputPath))
        print("Wrote the history of \(runs.count) runs to \(options.outputPath)")
        exitProcess(0)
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
            subject: options.subject, date: Date(),
            links: UnavailableLinks(runURL: options.runURL),
            results: readTestResults(availableJUnitFiles(options.junitInputs, note: note)),
            timing: readTestTiming(options.testTimingPath))
        try write(site.files, to: URL(fileURLWithPath: options.outputFolder))
        print("Wrote \(site.files.count) files to \(options.outputFolder)")
        exitProcess(0)
    } catch {
        fail("covane unavailable: \(message(for: error))", status: 1)
    }
}

/// `covane record`: runs a command, writes JUnit XML, and exits with its status.
func record(arguments: [String]) -> Never {
    let options: RecordOptions
    do {
        options = try RecordOptions(arguments: arguments)
    } catch {
        fail("covane record: \(error)\n\(RecordOptions.usage)", status: 64)
    }
    runRecord(options: options)
}

/// `covane publish`: puts the report on the Pages branch (DESIGN.md D9).
func publish(arguments: [String]) -> Never {
    let options: PublishOptions
    do {
        options = try PublishOptions(arguments: arguments)
    } catch {
        fail("covane publish: \(error)\n\(PublishOptions.usage)", status: 64)
    }
    do {
        print(try Publisher(options: options).publish())
        exitProcess(0)
    } catch {
        fail("covane publish: \(message(for: error))", status: 1)
    }
}

@main
struct CovaneCommand {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if let help = CommandHelp.text(for: arguments) {
            print(help)
            exitProcess(0)
        }

        if arguments.first == HistoryOptions.commandWord {
            writeHistory(arguments: Array(arguments.dropFirst()))
        }

        if arguments.first == PublishOptions.commandWord {
            publish(arguments: Array(arguments.dropFirst()))
        }

        if arguments.first == TimeOptions.commandWord {
            let options: TimeOptions
            do {
                options = try TimeOptions(arguments: Array(arguments.dropFirst()))
            } catch {
                fail("covane time: \(error)\n\(TimeOptions.usage)", status: 64)
            }
            do {
                exitProcess(try runTime(options: options))
            } catch {
                fail("covane time: \(message(for: error))", status: 1)
            }
        }

        if arguments.first == RecordOptions.commandWord {
            record(arguments: Array(arguments.dropFirst()))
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

        runReport(options: options)
    }
}

func runReport(options: ReportOptions) {
    do {
        if options.publishedSource != nil {
            throw CommandError(message: "--published is not yet supported")
        }
        if let pagesRef = options.pagesRef, pagesRef.branchName == nil {
            throw CommandError(
                message: "--pages-ref \(pagesRef.fullRef) is not yet supported; pass a branch ref")
        }
        if options.remote != ReportOptions.defaultRemote {
            throw CommandError(
                message: "--remote \(options.remote) is not yet supported; only "
                    + "\(ReportOptions.defaultRemote) is supported")
        }
        let export = try CoverageExport(json: exportJSON(options))
        let reported = reportedCommit(options)
        let pagesBranch = options.pagesRef?.branchName
        let publishedRuns = pagesBranch.map(pagesBranchRuns) ?? []
        let site = try CoverageSite(
            export: export,
            sourceRoots: options.sourceRoots.map {
                SourceRoot(
                    label: $0.label,
                    folder: URL(fileURLWithPath: $0.folder).standardizedFileURL.path)
            },
            title: options.title, tests: testRun(options), commit: reported.commit,
            subject: reported.subject, date: Date(),
            baseline: baseline(options, publishedRuns: publishedRuns),
            historyPath: pagesBranch == nil ? nil : "../index.html",
            publishedRuns: publishedRuns, timing: readTestTiming(options.testTimingPath)
        ) { path in
            try String(contentsOfFile: path, encoding: .utf8)
        }
        if site.filesOutsideSources > 0 {
            let folders = options.sourceRoots.map(\.folder).joined(separator: ", ")
            note("left out \(site.filesOutsideSources) files outside \(folders)")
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
}

/// The run's tests as the options give them: JUnit files read and merged, or the counts.
func testRun(_ options: ReportOptions) throws -> TestRun? {
    guard !options.junitPaths.isEmpty else {
        return options.tests.map(TestRun.counts)
    }
    return .results(try readTestResults(junitFiles(options.junitInputs)))
}

/// Says on stderr what the report goes on without.
func note(_ text: String) {
    FileHandle.standardError.write(Data("covane: note: \(text)\n".utf8))
}

/// Published runs for the baseline and trend (D6). Unlike a named file, runs found by
/// looking are optional: what can't be read is noted on stderr and the report goes on.
func pagesBranchRuns(_ branch: String) -> [RunTotals] {
    let runs = PagesBranch(name: branch, note: note).runs()
    let baseline = RunTotals.baseline(among: runs)
    if baseline == nil && !runs.isEmpty {
        note("branch \(branch) has no run with coverage, so no baseline")
    }
    return runs
}

/// The earlier run to compare with; stops the command when it can't be used, since a
/// report silently built without its deltas would mislead.
func baseline(_ options: ReportOptions, publishedRuns: [RunTotals]) throws -> RunTotals? {
    if options.pagesRef != nil {
        return RunTotals.baseline(among: publishedRuns)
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

/// The export `--export` names, or without it one made for the package here or at
/// `--package-path` (D2).
func exportJSON(_ options: ReportOptions) throws -> Data {
    guard let path = options.exportPath else {
        return try exportSwiftPMCoverage(packagePath: options.packagePath, note: note)
    }
    return try Data(contentsOf: URL(fileURLWithPath: path))
}

/// The commit and subject to record, from the options or the repository here (D7).
func reportedCommit(_ options: ReportOptions) -> ReportedCommit {
    let reported = ReportedCommit(commit: options.commit, subject: options.subject) {
        try Git().run($0)
    }
    if let omission = reported.omissionNote { note(omission) }
    return reported
}
