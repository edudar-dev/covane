// covane: writes the coverage site and the job summary for one llvm-cov export.
// The logic lives in the CovaneCore library; this file only reads and writes files.
// Exit status: 0 on success, 64 (EX_USAGE) for bad arguments, 1 for anything else.
// Files already in the output folder are overwritten, never deleted.

import CovaneCore
import Foundation

func fail(_ message: String, status: Int32) -> Never {
    FileHandle.standardError.write(Data((SecretRedactor.redact(message) + "\n").utf8))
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
    case let error as PublishBundleMetadataError: error.description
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
    let appearanceArguments: AppearanceArguments
    do {
        appearanceArguments = try AppearanceArguments(arguments)
        options = try HistoryOptions(arguments: appearanceArguments.commandArguments)
    } catch {
        fail("covane history: \(error)\n\(HistoryOptions.usage)", status: 64)
    }
    do {
        let runs = try readRuns(in: URL(fileURLWithPath: options.runsFolder))
        let appearance = try appearanceArguments.load()
        appearance.seriesWarnings(for: runs.map(\.totals)).forEach(warn)
        try writeHistoryPage(
            title: options.title, runs: runs, to: URL(fileURLWithPath: options.outputPath),
            appearance: appearance)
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
    let appearanceArguments: AppearanceArguments
    do {
        appearanceArguments = try AppearanceArguments(arguments)
        options = try UnavailableOptions(arguments: appearanceArguments.commandArguments)
    } catch {
        fail("covane unavailable: \(error)\n\(UnavailableOptions.usage)", status: 64)
    }
    do {
        let date = try reportDate()
        let runURL = CIRunURL.resolve(
            explicit: options.runURL, environment: ProcessInfo.processInfo.environment)
        let site = try UnavailableSite(
            title: options.title, reason: options.reason, commit: options.commit,
            subject: options.subject, date: date,
            links: UnavailableLinks(runURL: runURL),
            results: readTestResults(availableJUnitFiles(options.junitInputs, note: note)),
            timing: readTestTimings(options.testTimingPaths),
            appearance: try appearanceArguments.load())
        try write(site.files, to: URL(fileURLWithPath: options.outputFolder))
        print("Wrote \(site.files.count) files to \(options.outputFolder)")
        exitProcess(0)
    } catch {
        fail("covane unavailable: \(message(for: error))", status: 1)
    }
}

/// `covane colors`: prints the colours a report would be built with, as settings (D4).
func printColours(arguments: [String]) -> Never {
    let appearanceArguments: AppearanceArguments
    do {
        appearanceArguments = try AppearanceArguments(arguments)
        _ = try ColorsOptions(arguments: appearanceArguments.commandArguments)
    } catch {
        fail("covane colors: \(error)\n\(ColorsOptions.usage)", status: 64)
    }
    do {
        let appearance = try appearanceArguments.load()
        appearance.seriesWarningsIfAllRecorded.forEach(warn)
        appearance.settingsBlockNotes.forEach(note)
        print(appearance.settingsBlock)
        exitProcess(0)
    } catch {
        fail("covane colors: \(message(for: error))", status: 1)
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

/// Resolves `--bundle` metadata for `covane publish` when a bundle folder is given.
func resolvePublishOptions(
    _ parsed: PublishOptions,
    note: (String) -> Void = note
) throws -> PublishOptions {
    guard let bundleFolder = parsed.bundleFolder else { return parsed }
    let metaURL = URL(fileURLWithPath: bundleFolder, isDirectory: true)
        .appendingPathComponent(PublishBundleMetadata.fileName)
    let metadata: PublishBundleMetadata?
    if FileManager.default.fileExists(atPath: metaURL.path) {
        metadata = try PublishBundleMetadata(json: Data(contentsOf: metaURL))
    } else {
        note("no \(PublishBundleMetadata.fileName) in \(bundleFolder); publishing with defaults")
        metadata = nil
    }
    return try parsed.resolved(with: metadata) { path in
        FileManager.default.fileExists(atPath: path)
    }
}

/// `covane publish`: puts the report on the Pages branch (DECISIONS.md D9).
func publish(arguments: [String]) -> Never {
    let parsed: PublishOptions
    let appearanceArguments: AppearanceArguments
    do {
        appearanceArguments = try AppearanceArguments(arguments)
        parsed = try PublishOptions(arguments: appearanceArguments.commandArguments)
    } catch {
        fail("covane publish: \(error)\n\(PublishOptions.usage)", status: 64)
    }
    let options: PublishOptions
    do {
        options = try resolvePublishOptions(parsed)
    } catch let error as ReportOptionsError {
        fail("covane publish: \(error)\n\(PublishOptions.usage)", status: 64)
    } catch {
        fail("covane publish: \(message(for: error))", status: 1)
    }
    do {
        print(try Publisher(options: options, appearance: try appearanceArguments.load()).publish())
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

        if arguments.first == ColorsOptions.commandWord {
            printColours(arguments: Array(arguments.dropFirst()))
        }

        if arguments.first == RecordOptions.commandWord {
            record(arguments: Array(arguments.dropFirst()))
        }

        if arguments.first == UnavailableOptions.commandWord {
            writeUnavailable(arguments: Array(arguments.dropFirst()))
        }

        let options: ReportOptions
        let appearanceArguments: AppearanceArguments
        do {
            appearanceArguments = try AppearanceArguments(arguments)
            options = try ReportOptions(arguments: appearanceArguments.commandArguments)
        } catch {
            fail("covane: \(error)\n\(ReportOptions.usage)", status: 64)
        }

        runReport(options: options, appearanceArguments: appearanceArguments)
    }
}

func runReport(options: ReportOptions, appearanceArguments: AppearanceArguments) {
    let reported = reportedCommit(options)
    do {
        let appearance = try appearanceArguments.load()
        let date = try reportDate()
        let loadedExport = try exportJSON(options)
        if let saveExportPath = options.saveExportPath {
            let saveURL = URL(fileURLWithPath: saveExportPath)
            try FileManager.default.createDirectory(
                at: saveURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try loadedExport.json.write(to: saveURL)
        }
        let export = try CoverageExport(json: loadedExport.json)
        let published = loadPublishedBaseline(options)
        let hasPublishedSource = options.pagesRef != nil || options.publishedSource != nil
        let site = try CoverageSite(
            export: export,
            sourceRoots: options.sourceRoots.map {
                SourceRoot(
                    label: $0.label,
                    folder: URL(fileURLWithPath: $0.folder).standardizedFileURL.path)
            },
            title: options.title, tests: testRun(options), commit: reported.commit,
            subject: reported.subject, date: date,
            baseline: try baseline(options, publishedRuns: published.runs),
            baselineNotice: published.notice,
            historyPath: hasPublishedSource ? "../index.html" : nil,
            publishedRuns: published.runs, timing: readTestTimings(options.testTimingPaths),
            appearance: appearance,
            incompleteCoverage: loadedExport.incompleteCoverage
        ) { path in
            try String(contentsOfFile: path, encoding: .utf8)
        }
        site.seriesWarnings.forEach(warn)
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
        writeUnavailableSummary(options, reason: message(for: error), commit: reported.commit)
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
    FileHandle.standardError.write(Data("covane: note: \(SecretRedactor.redact(text))\n".utf8))
}

/// Says on stderr what will be hard to read in the report that is being built.
func warn(_ text: String) {
    FileHandle.standardError.write(
        Data("covane: warning: \(SecretRedactor.redact(text))\n".utf8))
}

/// Loads published runs and an optional safe UI notice from `--pages-ref` or `--published`.
func loadPublishedBaseline(_ options: ReportOptions) -> (runs: [RunTotals], notice: String?) {
    if let pagesRef = options.pagesRef {
        return pagesBranchRuns(ref: pagesRef, remote: options.remote)
    }
    guard let source = options.publishedSource else {
        return ([], nil)
    }
    switch source {
    case .directory(let folder):
        return localPublishedRuns(in: folder)
    case .s3, .gcs, .azureBlob:
        do {
            return cloudPublishedRuns(target: try CloudStorageTarget(source))
        } catch {
            note("cannot load published baseline (\(message(for: error))), so no baseline")
            return ([], "Published baseline could not be loaded.")
        }
    }
}

/// Published runs from a cloud object-storage destination for the baseline and trend.
func cloudPublishedRuns(
    target: CloudStorageTarget,
    cloudStorage: CloudStorage = CloudStorage(),
    note: (String) -> Void = note
) -> (runs: [RunTotals], notice: String?) {
    let tempRoot = FileManager.default.temporaryDirectory
        .appendingPathComponent("covane-cloud-baseline-\(UUID().uuidString)")
    do {
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
    } catch {
        note("cannot create temporary folder for published baseline (\(error)), so no baseline")
        return ([], "Published baseline could not be loaded.")
    }
    defer { try? FileManager.default.removeItem(at: tempRoot) }

    let runsURL = tempRoot.appendingPathComponent(PublishedLayout.runsFolder)
    do {
        try FileManager.default.createDirectory(at: runsURL, withIntermediateDirectories: true)
        try cloudStorage.fetchTotals(from: target, into: runsURL)
    } catch {
        note(
            "cannot load published baseline from \(target.label) (\(message(for: error))), so no baseline"
        )
        return ([], "Published baseline could not be loaded.")
    }
    return decodePublishedRuns(in: runsURL, sourceLabel: target.label, note: note)
}

/// Published runs for the baseline and trend (D6). Unlike a named file, runs found by
/// looking are optional: what can't be read is noted on stderr and the report goes on.
func pagesBranchRuns(ref: GitRef, remote: String) -> (runs: [RunTotals], notice: String?) {
    PagesBranch(ref: ref, remote: remote, note: note).loadRuns()
}

/// Published runs from a local directory for the baseline and trend.
func localPublishedRuns(in folderPath: String) -> (runs: [RunTotals], notice: String?) {
    let publishedURL = URL(fileURLWithPath: folderPath)
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: publishedURL.path, isDirectory: &isDirectory),
        isDirectory.boolValue
    else {
        note("cannot read published folder \(folderPath), so no baseline")
        return ([], "Published baseline could not be loaded.")
    }
    let runsURL = publishedURL.appendingPathComponent(PublishedLayout.runsFolder)
    var runsIsDir: ObjCBool = false
    guard FileManager.default.fileExists(atPath: runsURL.path, isDirectory: &runsIsDir) else {
        note(
            "published folder \(folderPath) has no runs under \(PublishedLayout.runsFolder)/, "
                + "so no baseline")
        return ([], nil)
    }
    guard runsIsDir.boolValue else {
        note("cannot list \(PublishedLayout.runsFolder)/ in \(folderPath), so no baseline")
        return ([], "Published baseline could not be loaded.")
    }
    return decodePublishedRuns(in: runsURL, sourceLabel: folderPath, note: note)
}

private func decodePublishedRuns(
    in runsURL: URL, sourceLabel: String, note: (String) -> Void
) -> (runs: [RunTotals], notice: String?) {
    let folders: [URL]
    do {
        folders = try FileManager.default.contentsOfDirectory(
            at: runsURL, includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    } catch {
        note(
            "cannot list \(PublishedLayout.runsFolder)/ in \(sourceLabel) (\(error)), so no baseline"
        )
        return ([], "Published baseline could not be loaded.")
    }
    if folders.isEmpty {
        note(
            "published source \(sourceLabel) has no runs under \(PublishedLayout.runsFolder)/, "
                + "so no baseline")
        return ([], nil)
    }
    let runs: [RunTotals] = folders.compactMap { folder in
        let file = folder.appendingPathComponent(RunTotals.fileName)
        do {
            return try RunTotals(json: Data(contentsOf: file))
        } catch let error as RunTotalsError {
            note(
                "skipped \(folder.lastPathComponent)/\(RunTotals.fileName) in \(sourceLabel): \(error)"
            )
        } catch {
            note(
                "skipped \(folder.lastPathComponent)/\(RunTotals.fileName) in \(sourceLabel): "
                    + "missing or not a Covane totals.json")
        }
        return nil
    }
    if runs.isEmpty {
        return ([], "Published baseline runs could not be read.")
    }
    if RunTotals.baseline(among: runs) == nil {
        note("published source \(sourceLabel) has no run with coverage, so no baseline")
    }
    return (runs, nil)
}

/// The earlier run to compare with; throws when it can't be used, since a
/// report silently built without its deltas would mislead.
func baseline(_ options: ReportOptions, publishedRuns: [RunTotals]) throws -> RunTotals? {
    if options.pagesRef != nil || options.publishedSource != nil {
        return RunTotals.baseline(among: publishedRuns)
    }
    guard let path = options.baselinePath else { return nil }
    let json: Data
    do {
        json = try Data(contentsOf: URL(fileURLWithPath: path))
    } catch {
        throw CommandError(
            message: "cannot read baseline \(path): \(error.localizedDescription)")
    }
    do {
        let totals = try RunTotals(json: json)
        try totals.requireCoverage()
        return totals
    } catch let error as RunTotalsError {
        throw CommandError(message: "baseline \(path): \(error)")
    } catch {
        throw CommandError(message: "baseline \(path) is not a Covane totals.json.")
    }
}

/// The export `--export` names, or without it one made for the package here or at
/// `--package-path` (D2).
func exportJSON(_ options: ReportOptions) throws -> SwiftPMCoverageExport {
    guard let path = options.exportPath else {
        return try exportSwiftPMCoverage(packagePath: options.packagePath, note: note)
    }
    // Foundation's own wording for this differs by platform, and the job summary quotes it.
    guard FileManager.default.fileExists(atPath: path) else {
        throw CommandError(message: "There is no coverage export at \(path).")
    }
    return SwiftPMCoverageExport(
        json: try Data(contentsOf: URL(fileURLWithPath: path)),
        incompleteCoverage: options.coverageStatus == .incomplete)
}

/// Returns the build date from `SOURCE_DATE_EPOCH` when set, otherwise `now`.
/// - Throws: `CommandError` if `SOURCE_DATE_EPOCH` is set to a non-empty value other than a
///   non-negative integer Unix timestamp.
func reportDate(
    environment: [String: String] = ProcessInfo.processInfo.environment,
    now: Date = Date()
) throws -> Date {
    guard let raw = environment["SOURCE_DATE_EPOCH"], !raw.isEmpty else {
        return now
    }
    guard raw.allSatisfy({ $0.isASCII && $0.isNumber }), let seconds = Int64(raw) else {
        throw CommandError(
            message:
                "SOURCE_DATE_EPOCH must be a non-negative integer Unix timestamp, not \"\(raw)\"."
        )
    }
    return Date(timeIntervalSince1970: TimeInterval(seconds))
}

/// The commit and subject to record, from the options or the repository here (D7).
func reportedCommit(_ options: ReportOptions) -> ReportedCommit {
    let reported = ReportedCommit(commit: options.commit, subject: options.subject) {
        try Git().run($0)
    }
    if let omission = reported.omissionNote { note(omission) }
    return reported
}
