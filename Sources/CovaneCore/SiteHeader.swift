/// The top of every page: the project's name and the tabs that move between the
/// coverage report, test results and available history (docs/DESIGN.md, D4).
struct SiteHeader {
    enum Tab {
        case coverage
        case tests
        case history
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

    /// The heading and the tabs, for the page to put at the top of its `<header>`.
    var html: String {
        TemplateRenderer.embedded.renderEmbedded("partials/site-header", with: templateValue)
    }

    var templateValue: TemplateValue {
        var tabs: [TemplateValue] = [
            tabValue(.coverage, label: "Coverage", href: rootPath + IndexPage.sitePath)
        ]
        if hasTestsPage {
            tabs.append(tabValue(.tests, label: "Tests", href: rootPath + TestsPage.sitePath))
        }
        if let historyPath = run.historyPath {
            let href = currentTab == .history ? "index.html" : rootPath + historyPath
            tabs.append(tabValue(.history, label: "History", href: href))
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

    private var runText: String? {
        let shortCommit = run.commit.map { String($0.prefix(PublishedLayout.shortCommitLength)) }
        let parts = [shortCommit, run.subject].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func tabValue(_ tab: Tab, label: String, href: String) -> TemplateValue {
        .object([
            "href": .string(href),
            "label": .string(label),
            "isCurrent": .bool(tab == currentTab),
        ])
    }
}
