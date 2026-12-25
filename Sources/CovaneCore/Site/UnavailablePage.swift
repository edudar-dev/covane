import Foundation

/// Navigation destinations for a run without coverage (DECISIONS.md D8).
public struct UnavailableLinks: Sendable {
    let runURL: String?
    let previousReportPath: String?
    let previousRunLabel: String?
    let historyPath: String?

    /// Links only to an available run that publishing will retain.
    public init(runURL: String?, publishedRuns: [HistoryRun]) {
        let previous = publishedRuns.filter { $0.totals.unavailable == nil }
            .max { $0.totals.date < $1.totals.date }
        self.init(
            runURL: runURL, previousReportPath: previous.map { "../" + $0.folder + "/index.html" },
            previousRunLabel: previous?.folder, historyPath: "../index.html")
    }

    public init(
        runURL: String? = nil, previousReportPath: String? = nil, previousRunLabel: String? = nil,
        historyPath: String? = nil
    ) {
        self.runURL = runURL
        self.previousReportPath = previousReportPath
        self.previousRunLabel = previousRunLabel
        self.historyPath = historyPath
    }
}

/// The reason coverage is missing and links to the available results.
public struct UnavailablePage: Sendable {
    public static let sitePath = IndexPage.sitePath

    private let links: UnavailableLinks
    private let title: String
    private let reason: String
    private let commit: String?
    private let subject: String?
    private let date: Date?
    private let hasTestResults: Bool
    private let results: TestResults?
    private let icon: ReportIcon?

    /// - Parameters:
    ///   - title: the project's name, shown as given.
    ///   - reason: why there is no coverage; escaped, since CI supplies it.
    ///   - commit: the commit the run was built from, shown shortened.
    ///   - subject: the commit's first message line.
    ///   - date: when the run was built, shown in the viewer's time zone below the heading.
    public init(
        title: String, reason: String, commit: String?, subject: String?, date: Date? = nil,
        links: UnavailableLinks = UnavailableLinks(), hasTestResults: Bool = false,
        results: TestResults? = nil, icon: ReportIcon? = nil
    ) {
        self.links = links
        self.title = title
        self.reason = reason
        self.commit = commit
        self.subject = subject
        self.date = date
        self.hasTestResults = hasTestResults || !(results?.cases.isEmpty ?? true)
        self.results = results
        self.icon = icon
    }

    public var html: String {
        let header = SiteHeader(
            title: title, currentTab: .coverage, hasTestsPage: true, rootPath: "",
            run: ReportHeader(
                commit: commit, subject: subject, date: date, historyPath: links.historyPath,
                icon: icon))
        let failures = results.map(TestsPage.failureValues(for:)) ?? []
        return TemplateRenderer.embedded.renderEmbeddedPage(
            "unavailable",
            with: [
                "pageTitle": .string(header.pageTitle),
                "stylesheetHref": .string(SiteStylesheet.fileName),
                "bodyClass": .string("unavailable-page"),
                "header": header.templateValue,
                "reason": .string(reason),
                "hasFailures": .bool(!failures.isEmpty),
                "failures": .array(failures),
                "hasTestResults": .bool(hasTestResults),
                "runURL": links.runURL.map(TemplateValue.string) ?? .bool(false),
                "previousReportPath": links.previousReportPath.map(TemplateValue.string)
                    ?? .bool(false),
                "previousRunLabel": links.previousRunLabel.map(TemplateValue.string)
                    ?? .bool(false),
            ]
        )
    }
}
