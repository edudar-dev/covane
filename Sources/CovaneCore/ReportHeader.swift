/// Run details shared by the coverage and tests pages. A missing history destination
/// omits that tab, so standalone reports never link outside their output folder.
public struct ReportHeader: Sendable {
    let commit: String?
    let subject: String?
    let historyPath: String?

    /// `historyPath` is relative to the report root, including from source pages.
    public init(commit: String? = nil, subject: String? = nil, historyPath: String? = nil) {
        self.commit = commit
        self.subject = subject
        self.historyPath = historyPath
    }
}
