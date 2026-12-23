import CovaneCore
import Foundation

/// Writes `--summary` for a report that can't be built, so the CI job page still says why.
/// Problems on the way are only noted: they must not replace the report's own error.
func writeUnavailableSummary(_ options: ReportOptions, reason: String, commit: String?) {
    guard let path = options.summaryPath else { return }
    let results = readableTestResults(options.junitInputs)
    let folder = FileManager.default.currentDirectoryPath
    let summary = UnavailableJobSummary(
        reason: reason, tests: results?.counts ?? options.tests,
        testGroups: results?.groups.map {
            RunTotals.TestGroup(label: $0.label, counts: $0.counts)
        } ?? [],
        commit: commit,
        checkoutFolders: [folder, URL(fileURLWithPath: folder).standardizedFileURL.path])
    do {
        try Data(summary.markdown.utf8).write(to: URL(fileURLWithPath: path))
    } catch {
        note("cannot write the summary: \(message(for: error))")
    }
}

/// Every JUnit file that can be read; nil when there is none.
private func readableTestResults(_ inputs: [JUnitInput]) -> TestResults? {
    let files = inputs.flatMap { input -> [JUnitInput] in
        do {
            return try availableJUnitFiles([input], note: note)
        } catch {
            note(message(for: error))
            return []
        }
    }
    let results = files.compactMap { file -> TestResults? in
        do {
            return try readTestResults([file])
        } catch {
            note(message(for: error))
            return nil
        }
    }
    return results.isEmpty ? nil : TestResults(merging: results)
}
