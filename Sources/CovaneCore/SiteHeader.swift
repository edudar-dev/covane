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
        var tabs = [tabMarkup(.coverage, name: "Coverage", file: IndexPage.sitePath)]
        if hasTestsPage {
            tabs.append(tabMarkup(.tests, name: "Tests", file: TestsPage.sitePath))
        }
        if let historyPath = run.historyPath {
            let path = currentTab == .history ? "index.html" : rootPath + historyPath
            let current = currentTab == .history ? #" aria-current="page""# : ""
            tabs.append(#"<a href="\#(escapingHTML(path))"\#(current)>History</a>"#)
        }
        return """
            <div class="site-heading"><h1 class="site-title">\(escapingHTML(title))</h1>\(runMarkup)</div>
            <nav class="tabs" aria-label="Report">\(tabs.joined())</nav>
            """
    }

    private var runMarkup: String {
        let shortCommit = run.commit.map { String($0.prefix(PublishedLayout.shortCommitLength)) }
        let parts = [shortCommit, run.subject].compactMap { $0 }.filter { !$0.isEmpty }
        guard !parts.isEmpty else { return "" }
        return #"<span class="run">\#(escapingHTML(parts.joined(separator: " · ")))</span>"#
    }

    private func tabMarkup(_ tab: Tab, name: String, file: String) -> String {
        let current = tab == currentTab ? #" aria-current="page""# : ""
        return #"<a href="\#(rootPath)\#(file)"\#(current)>\#(name)</a>"#
    }
}
