import Foundation

/// Run details shared by the coverage and tests pages. A missing history destination
/// omits that tab, so standalone reports never link outside their output folder.
public struct ReportHeader: Sendable {
    let commit: String?
    let subject: String?
    let date: Date?
    let historyPath: String?
    let icon: ReportIcon?

    /// `date` is when the run was built, shown in the viewer's time zone;
    /// `historyPath` is relative to the report root, including from source pages.
    public init(
        commit: String? = nil, subject: String? = nil, date: Date? = nil,
        historyPath: String? = nil, icon: ReportIcon? = nil
    ) {
        self.commit = commit
        self.subject = subject
        self.date = date
        self.historyPath = historyPath
        self.icon = icon
    }

    /// Relative path to `latest.json` beside the History page, or nil for standalone reports.
    var latestRunPath: String? {
        guard let historyPath else { return nil }
        if let slash = historyPath.lastIndex(of: "/") {
            return String(historyPath[...slash]) + LatestRun.fileName
        }
        return LatestRun.fileName
    }

    /// Template payload for the hidden not-latest notice container, or false for standalone
    /// reports.
    var notLatestNoticeValue: TemplateValue {
        guard let historyPath, let latestRunPath else { return .bool(false) }
        return .object([
            "latestUrl": .string(latestRunPath),
            "historyUrl": .string(historyPath),
        ])
    }
}
