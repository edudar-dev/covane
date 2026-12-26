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

/// Every `<commit>/totals.json` below the runs folder (DECISIONS.md D7).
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

/// Writes the page above the runs, the stylesheet it links, and `latest.json` beside it.
/// - Throws: `HistoryPageError.noRuns` when `runs` is empty.
@discardableResult
func writeHistoryPage(
    title: String, runs: [HistoryRun], to output: URL, appearance: ReportAppearance? = nil
) throws -> HistoryPage {
    let page = try HistoryPage(
        title: title, runs: runs, icon: appearance?.icon,
        thresholds: appearance?.thresholds ?? .defaults)
    let folder = output.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data(page.html.utf8).write(to: output)
    try Data((appearance?.stylesheet ?? SiteStylesheet.contents).utf8).write(
        to: folder.appendingPathComponent(HistoryPage.stylesheetPath))
    try page.latestRun.json().write(
        to: folder.appendingPathComponent(LatestRun.fileName))
    return page
}

/// The JUnit files the inputs name, in argument order, listing the folders among them.
/// - Throws: `JUnitFolderError`, or what listing a folder throws.
func junitFiles(_ inputs: [JUnitInput]) throws -> [JUnitInput] {
    try inputs.flatMap { try $0.files(at: junitPath($0.path)) }
}

/// `junitFiles` for a run without coverage: its tests may have stopped before writing
/// anything, so a missing or empty folder is only noted.
func availableJUnitFiles(_ inputs: [JUnitInput], note: (String) -> Void) throws -> [JUnitInput] {
    try inputs.flatMap { input in
        do {
            return try junitFiles([input])
        } catch let error as JUnitFolderError {
            note(error.description)
            return []
        }
    }
}

private func junitPath(_ path: String) throws -> JUnitPath {
    func isFolder(_ path: String) -> Bool {
        var isDirectory: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory)
            && isDirectory.boolValue
    }
    guard FileManager.default.fileExists(atPath: path) else { return .nothing }
    guard isFolder(path) else { return .file }
    let names = try FileManager.default.contentsOfDirectory(atPath: path)
    let folder = URL(fileURLWithPath: path)
    return .folder(fileNames: names.filter { !isFolder(folder.appendingPathComponent($0).path) })
}

/// Reads each JUnit file once, preserving groups.
/// - Throws: `CommandError` naming a file that isn't JUnit XML, or what reading one throws.
func readTestResults(_ files: [JUnitInput]) throws -> TestResults {
    try TestResults(
        merging: files.map { file in
            let xml = try Data(contentsOf: URL(fileURLWithPath: file.path))
            do {
                return try TestResults(junitXML: xml, label: file.label)
            } catch let error as TestResultsError {
                throw CommandError(message: "\(file.path): \(error)")
            }
        })
}

/// Reads and merges timing files. Missing files are noted and skipped while still counting
/// toward the input arity so a surviving single file does not become a whole-run duration;
/// other I/O and validation failures stop the report.
func readTestTimings(_ paths: [String]) throws -> TestTiming? {
    let loaded = try paths.map(readTestTiming)
    guard loaded.contains(where: { $0 != nil }) else { return nil }
    return try TestTiming(merging: loaded)
}

/// Missing timing is noted and omitted; other I/O and validation failures stop the report.
func readTestTiming(_ path: String?) throws -> TestTiming? {
    guard let path else { return nil }
    let json: Data
    do {
        json = try Data(contentsOf: URL(fileURLWithPath: path))
    } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
        note("test timing is unavailable: no file at \(path)")
        return nil
    }
    return try TestTiming(json: json)
}
