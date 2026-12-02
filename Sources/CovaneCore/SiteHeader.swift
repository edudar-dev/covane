/// The top of every page: the project's name and the tabs that move between the
/// coverage report and the test results (docs/DESIGN.md, D4).
struct SiteHeader {
    enum Tab {
        case coverage
        case tests
    }

    /// The project's name, shown as given.
    let title: String
    let currentTab: Tab
    /// The Tests tab is left out when the site has no tests page to link.
    let hasTestsPage: Bool
    /// The path from the page's folder back to the site's root: empty beside the index,
    /// `../` one folder down.
    let rootPath: String

    /// The heading and the tabs, for the page to put at the top of its `<header>`.
    var html: String {
        var tabs = [tabMarkup(.coverage, name: "Coverage", file: IndexPage.sitePath)]
        if hasTestsPage {
            tabs.append(tabMarkup(.tests, name: "Tests", file: TestsPage.sitePath))
        }
        return """
            <h1 class="site-title">\(escapingHTML(title))</h1>
            <nav class="tabs" aria-label="Report">\(tabs.joined())</nav>
            """
    }

    private func tabMarkup(_ tab: Tab, name: String, file: String) -> String {
        let current = tab == currentTab ? #" aria-current="page""# : ""
        return #"<a href="\#(rootPath)\#(file)"\#(current)>\#(name)</a>"#
    }
}
