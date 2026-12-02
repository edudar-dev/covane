/// The front page of a run that has no coverage (DESIGN.md D8): it says so, and why.
public struct UnavailablePage: Sendable {
    public static let sitePath = IndexPage.sitePath
    public static let notice = "Coverage is not available for this commit."

    private let title: String
    private let reason: String
    private let commit: String?
    private let subject: String?

    /// - Parameters:
    ///   - title: the project's name, shown as given.
    ///   - reason: why there is no coverage; escaped, since CI supplies it.
    ///   - commit: the commit the run was built from, shown as given.
    ///   - subject: the commit's first message line.
    public init(title: String, reason: String, commit: String?, subject: String?) {
        self.title = title
        self.reason = reason
        self.commit = commit
        self.subject = subject
    }

    public var html: String {
        """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escapingHTML(title))</title>
        <link rel="stylesheet" href="\(SiteStylesheet.fileName)">
        </head>
        <body class="unavailable-page">
        <header class="page-header">
        <h1 class="site-title">\(escapingHTML(title))</h1>
        \(commitMarkup)
        </header>
        <main>
        <p class="notice">\(Self.notice)</p>
        <p class="reason">\(escapingHTML(reason))</p>
        </main>
        </body>
        </html>

        """
    }

    private var commitMarkup: String {
        let parts = [commit, subject].compactMap { $0 }.map(escapingHTML)
        guard !parts.isEmpty else { return "" }
        return #"<p class="totals">"# + parts.joined(separator: " · ") + "</p>"
    }
}
