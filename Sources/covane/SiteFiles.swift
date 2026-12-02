import CovaneCore
import Foundation

/// A failure whose message is already a sentence for the person running the command.
struct CommandError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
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

/// Every `<commit>/totals.json` below the runs folder (DESIGN.md D7).
/// - Throws: `CommandError` naming the folder that can't be read or the file that isn't a
///   Covane `totals.json`.
func readRuns(in runsFolder: URL) throws -> [HistoryRun] {
    let folders: [URL]
    do {
        folders = try FileManager.default.contentsOfDirectory(
            at: runsFolder, includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    } catch {
        throw CommandError(
            message: "cannot read the runs folder \(runsFolder.path): "
                + error.localizedDescription)
    }
    return try folders.map { folder in
        let file = folder.appendingPathComponent(RunTotals.fileName)
        do {
            return HistoryRun(
                folder: folder.lastPathComponent,
                totals: try RunTotals(json: Data(contentsOf: file)))
        } catch let error as RunTotalsError {
            throw CommandError(message: "\(file.path): \(error)")
        } catch {
            throw CommandError(
                message: "\(file.path) is missing or is not a Covane totals.json.")
        }
    }
}

/// Writes the page above the runs and the stylesheet it links, beside it.
/// - Throws: `HistoryPageError.noRuns` when `runs` is empty.
func writeHistoryPage(title: String, runs: [HistoryRun], to output: URL) throws {
    let page = try HistoryPage(title: title, runs: runs)
    let folder = output.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(page.html.utf8).write(to: output)
    try Data(SiteStylesheet.contents.utf8).write(
        to: folder.appendingPathComponent(HistoryPage.stylesheetPath))
}

/// Reads labelled JUnit inputs once, preserving groups and propagating malformed files.
func readTestResults(_ inputs: [JUnitInput]) throws -> TestResults {
    try TestResults(
        merging: inputs.map { input in
            try TestResults(
                junitXML: Data(contentsOf: URL(fileURLWithPath: input.path)), label: input.label)
        })
}
