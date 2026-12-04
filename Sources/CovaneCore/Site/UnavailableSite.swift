import Foundation

/// Every file of a run without coverage, including its available or empty test results.
/// Values only; writing them is the command's job.
public struct UnavailableSite: Sendable {
    public let files: [CoverageSite.File]

    /// - Parameter date: when the run was built; recorded in `totals.json`.
    public init(
        title: String, reason: String, commit: String?, subject: String?, date: Date,
        links: UnavailableLinks = UnavailableLinks(), results: TestResults? = nil,
        baseline: RunTotals? = nil
    ) throws {
        let page = UnavailablePage(
            title: title, reason: reason, commit: commit, subject: subject, links: links)
        let results = results ?? TestResults(merging: [])
        let totals = RunTotals(
            commit: commit, subject: subject, date: date, tests: results.counts, files: [],
            unavailable: reason, hasTestsPage: true,
            testGroups: results.groups.map {
                RunTotals.TestGroup(label: $0.label, counts: $0.counts, seconds: $0.seconds)
            })
        files = [
            CoverageSite.File(path: UnavailablePage.sitePath, contents: page.html),
            CoverageSite.File(
                path: RunTotals.fileName,
                contents: String(decoding: try totals.json(), as: UTF8.self)),
            CoverageSite.File(path: SiteStylesheet.fileName, contents: SiteStylesheet.contents),
            CoverageSite.File(
                path: TestsPage.sitePath,
                contents: TestsPage(
                    title: title, results: results, baseline: baseline,
                    run: ReportHeader(
                        commit: commit, subject: subject, historyPath: links.historyPath)
                ).html),
        ]
    }
}
