import Testing

@testable import CovaneCore

private func header(
    _ tab: SiteHeader.Tab = .coverage, hasTestsPage: Bool = true, title: String = "Kit",
    rootPath: String = ""
) -> String {
    SiteHeader(title: title, currentTab: tab, hasTestsPage: hasTestsPage, rootPath: rootPath).html
}

@Test func theProjectNameIsTheEscapedHeading() {
    #expect(header(title: "Kit & Tools").contains("Kit &amp; Tools</h1>"))
}

@Test func theCurrentTabIsMarkedAndTheOtherIsPlainLink() {
    #expect(
        header(.coverage).contains(
            #"<a href="index.html" aria-current="page">Coverage</a><a href="tests.html">Tests</a>"#)
    )
    #expect(
        header(.tests).contains(
            #"<a href="index.html">Coverage</a><a href="tests.html" aria-current="page">Tests</a>"#)
    )
}

@Test func theTabsLinkThroughTheRootPath() {
    let html = header(rootPath: "../../")

    #expect(html.contains(#"href="../../index.html""#))
    #expect(html.contains(#"href="../../tests.html""#))
}

@Test func withoutATestsPageOnlyTheCoverageTabShows() {
    let html = header(hasTestsPage: false)

    #expect(html.contains(">Coverage</a>"))
    #expect(!html.contains("Tests"))
}
