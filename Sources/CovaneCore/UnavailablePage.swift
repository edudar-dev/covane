/// Navigation destinations for a run without coverage (DESIGN.md D8).
public struct UnavailableLinks: Sendable {
    let runURL: String?
    let previousReportPath: String?
    let historyPath: String?

    /// Links only to an available run that publishing will retain.
    public init(runURL: String?, publishedRuns: [HistoryRun]) {
        let previous = publishedRuns.filter { $0.totals.unavailable == nil }
            .max { $0.totals.date < $1.totals.date }
        self.init(
            runURL: runURL, previousReportPath: previous.map { "../" + $0.folder + "/index.html" },
            historyPath: "../index.html")
    }

    public init(
        runURL: String? = nil, previousReportPath: String? = nil, historyPath: String? = nil
    ) {
        self.runURL = runURL
        self.previousReportPath = previousReportPath
        self.historyPath = historyPath
    }
}

/// The reason coverage is missing and links to the available results.
public struct UnavailablePage: Sendable {
    public static let sitePath = IndexPage.sitePath
    public static let notice = "Coverage is not available for this commit."

    private let links: UnavailableLinks
    private let title: String
    private let reason: String
    private let commit: String?
    private let subject: String?

    /// - Parameters:
    ///   - title: the project's name, shown as given.
    ///   - reason: why there is no coverage; escaped, since CI supplies it.
    ///   - commit: the commit the run was built from, shown shortened.
    ///   - subject: the commit's first message line.
    public init(
        title: String, reason: String, commit: String?, subject: String?,
        links: UnavailableLinks = UnavailableLinks()
    ) {
        self.links = links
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
        \(SiteHeader(title: title, currentTab: .coverage, hasTestsPage: true, rootPath: "",
                     run: ReportHeader(commit: commit, subject: subject, historyPath: links.historyPath)).html)
        </header>
        <main>
        <section class="card unavailable-card">
        <h2>Coverage unavailable</h2>
        <p class="notice">\(Self.notice)</p>
        <p class="reason">\(escapingHTML(reason))</p>
        \(linksMarkup)
        </section>
        </main>
        </body>
        </html>

        """
    }

    private var linksMarkup: String {
        let ci =
            links.runURL.map { #"<p><a href="\#(escapingHTML($0))">View CI run</a></p>"# } ?? ""
        let previous =
            links.previousReportPath.map {
                #"<p><a href="\#(escapingHTML($0))">Last run with coverage</a></p>"#
            } ?? "<p>No earlier run has data</p>"
        return ci + previous
    }
}
