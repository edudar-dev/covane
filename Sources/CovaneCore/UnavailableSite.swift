import Foundation

/// Every file of a run that has no coverage: the page, `totals.json` and the stylesheet.
/// Values only; writing them is the command's job.
public struct UnavailableSite: Sendable {
    public let files: [CoverageSite.File]

    /// - Parameter date: when the run was built; recorded in `totals.json`.
    public init(
        title: String, reason: String, commit: String?, subject: String?, date: Date
    ) throws {
        let page = UnavailablePage(title: title, reason: reason, commit: commit, subject: subject)
        let totals = RunTotals(
            unavailableBecause: reason, commit: commit, subject: subject, date: date)
        files = [
            CoverageSite.File(path: UnavailablePage.sitePath, contents: page.html),
            CoverageSite.File(
                path: RunTotals.fileName,
                contents: String(decoding: try totals.json(), as: UTF8.self)),
            CoverageSite.File(path: SiteStylesheet.fileName, contents: SiteStylesheet.contents),
        ]
    }
}
