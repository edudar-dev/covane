/// The top of every page: the project's name and the tabs that move between the
/// coverage report, test results and available history (docs/DESIGN.md, D4).
struct SiteHeader {
    enum Tab {
        case coverage
        case tests
        case history

        var label: String {
            switch self {
            case .coverage: "Coverage"
            case .tests: "Tests"
            case .history: "History"
            }
        }
    }

    /// The project's name, shown as given.
    let title: String
    let currentTab: Tab
    /// The Tests tab is left out when the site has no tests page to link.
    let hasTestsPage: Bool
    /// The path from the page's folder back to the site's root: empty beside the index,
    /// `../` one folder down.
    let rootPath: String

    var run = ReportHeader()

    /// Maximum length of the commit subject shown in `<title>`.
    static let maxTitleSubjectLength = 50

    /// The HTML `<title>` for a top-level tab page, including the active tab and any
    /// commit context.
    var pageTitle: String {
        pageTitleParts.joined(separator: " · ")
    }

    /// The HTML `<title>` for a subpage under the active tab (such as a source file).
    func pageTitle(for item: String) -> String {
        ([item] + pageTitleParts).joined(separator: " · ")
    }

    /// The heading and the tabs, for the page to put at the top of its `<header>`.
    var html: String {
        TemplateRenderer.embedded.renderEmbedded("partials/site-header", with: templateValue)
    }

    var templateValue: TemplateValue {
        var tabs: [TemplateValue] = [
            tabValue(
                .coverage, label: Tab.coverage.label, href: rootPath + IndexPage.sitePath)
        ]
        if hasTestsPage {
            tabs.append(
                tabValue(.tests, label: Tab.tests.label, href: rootPath + TestsPage.sitePath))
        }
        if let historyPath = run.historyPath {
            let href = currentTab == .history ? "index.html" : rootPath + historyPath
            tabs.append(tabValue(.history, label: Tab.history.label, href: href))
        }
        var fields: [String: TemplateValue] = [
            "title": .string(title),
            "tabs": .array(tabs),
        ]
        if let runText {
            fields["run"] = .string(runText)
        }
        return .object(fields)
    }

    private var shortCommit: String? {
        run.commit.map { String($0.prefix(PublishedLayout.shortCommitLength)) }
    }

    private var runText: String? {
        let parts = [shortCommit, run.subject].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var pageTitleParts: [String] {
        var parts = [currentTab.label]
        if let titleRunText {
            parts.append(titleRunText)
        }
        parts.append(title)
        return parts
    }

    private var titleRunText: String? {
        let truncatedSubject = run.subject.flatMap(Self.truncateTitleSubject)
        let parts = [shortCommit, truncatedSubject].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func truncateTitleSubject(_ subject: String) -> String? {
        let firstLine = subject.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let trimmed = firstLine.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.count > maxTitleSubjectLength else { return trimmed }
        var prefix = String(trimmed.prefix(maxTitleSubjectLength - 1))
        while prefix.last?.isWhitespace == true {
            prefix.removeLast()
        }
        return "\(prefix)…"
    }

    private func tabValue(_ tab: Tab, label: String, href: String) -> TemplateValue {
        .object([
            "href": .string(href),
            "label": .string(label),
            "isCurrent": .bool(tab == currentTab),
        ])
    }
}
