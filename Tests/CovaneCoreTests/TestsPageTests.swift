import CovaneCore
import Foundation
import Testing

private func page(_ cases: [TestResults.TestCase], title: String = "Coverage") -> String {
    TestsPage(title: title, results: TestResults(cases: cases)).html
}

private func testCase(
    _ suite: String, _ name: String, _ outcome: TestResults.Outcome = .passed,
    seconds: Double? = 0.002
) -> TestResults.TestCase {
    TestResults.TestCase(suite: suite, name: name, seconds: seconds, outcome: outcome)
}

private let failing = testCase(
    "PathTests", "rejectsEmpty()", .failed(message: "Expected <a> & b", details: "Path.swift:12"))

@Test func theCardsCountEveryOutcomeWithoutADuplicateHeaderSummary() {
    let html = page([
        testCase("PathTests", "joins()"), failing,
        testCase("FieldTests", "onLinux()", .skipped(message: "")),
    ])

    #expect(html.contains("1 passed · 1 failed · 1 skipped"))
    #expect(!html.contains(#"<p class="totals">"#))
}

@Test func aSingleTestShowsItsOutcomeInTheCards() {
    #expect(page([testCase("PathTests", "joins()")]).contains("1 passed · 0 failed · 0 skipped"))
}

@Test func theHeaderShowsBothTabsWithTestsSelected() {
    let html = page([])

    #expect(html.contains(#"<a href="index.html">Coverage</a>"#))
    #expect(html.contains(#"<a href="tests.html" aria-current="page">Tests</a>"#))
}

@Test func failuresComeFirstWithTheirEscapedMessageAndDetails() throws {
    let html = page([testCase("PathTests", "joins()"), failing])
    let failures = try #require(html.range(of: #"<section class="failures">"#))
    let suites = try #require(html.range(of: #"<details class="suite""#))

    #expect(failures.lowerBound < suites.lowerBound)
    #expect(html.contains("Expected &lt;a&gt; &amp; b"))
    #expect(html.contains("<pre>Path.swift:12</pre>"))
}

@Test func eachFailedCaseLinksToItsFailure() {
    let html = page([testCase("PathTests", "joins()"), failing])

    #expect(html.contains(#"<article class="failure" id="failure-1">"#))
    #expect(html.contains(##"<li class="failed"><a href="#failure-1">rejectsEmpty()</a> "##))
}

@Test func withoutFailuresThereIsNoFailureSection() {
    #expect(!page([testCase("PathTests", "joins()")]).contains(#"class="failures""#))
}

@Test func eachSuiteFoldsOutItsCasesWithOutcomeAndTime() {
    let html = page([
        testCase("PathTests", "joins()"), testCase("PathTests", "splits()", seconds: 1.5),
        testCase("FieldTests", "onLinux()", .skipped(message: "Needs Linux"), seconds: nil),
    ])

    #expect(html.contains(#"<details class="suite"><summary>PathTests"#))
    #expect(html.contains(#"<li class="passed">joins() <span class="time">2 ms</span></li>"#))
    #expect(html.contains(#"<span class="time">1.50 s</span>"#))
    #expect(
        html.contains(
            #"<li class="skipped">onLinux() <span class="reason">Needs Linux</span></li>"#))
}

@Test func aSuiteWithAFailureStartsOpen() {
    #expect(page([failing]).contains(#"<details class="suite" open><summary>PathTests"#))
}

@Test func theTitleIsEscaped() {
    #expect(page([], title: "Kit & Tools").contains("<title>Tests · Kit &amp; Tools</title>"))
}

private func groupedResults() throws -> TestResults {
    let passed = Data("<testsuite name=\"Shared\"><testcase name=\"passes\"/></testsuite>".utf8)
    let failed = Data(
        "<testsuite name=\"Shared\"><testcase name=\"fails\"><failure message=\"broken\"/></testcase></testsuite>"
            .utf8)
    return try TestResults(merging: [
        TestResults(junitXML: passed, label: "unit & fast"),
        TestResults(junitXML: failed, label: "smoke"),
    ])
}

@Test func groupedTestsShowCardsAndCombinedCounts() throws {
    let html = TestsPage(title: "Kit", results: try groupedResults()).html
    #expect(html.contains("<h2>unit &amp; fast</h2>"))
    #expect(html.contains("<h2>smoke</h2>"))
    #expect(html.contains("<h2>All groups</h2>"))
    #expect(html.contains("1 passed · 1 failed · 0 skipped"))
}

@Test func testFiltersIdentifyGroupsAndFailedCases() throws {
    let html = TestsPage(title: "Kit", results: try groupedResults()).html
    #expect(html.contains("type=\"search\""))
    #expect(html.contains("data-group-filter=\"1\""))
    #expect(html.contains("Failed only"))
    #expect(html.contains("data-test-group=\"1\""))
    #expect(html.contains("data-outcome=\"failed\""))
}

@Test func failedOnlyIsALabelledCheckboxSeparateFromGroupChoices() throws {
    let html = TestsPage(title: "Kit", results: try groupedResults()).html
    #expect(
        html.contains(
            #"<label class="failed-only"><input type="checkbox" id="failed-only"> Failed only</label>"#
        ))
    #expect(!html.contains(#"<button type="button" id="failed-only""#))
}

@Test func suitesWithTheSameNameStayInTheirGroups() throws {
    let html = TestsPage(title: "Kit", results: try groupedResults()).html
    #expect(html.components(separatedBy: "<summary>Shared").count == 3)
}

@Test func summariesIncludeNamedGroupOutcomes() throws {
    let results = try groupedResults()
    let groups = results.groups.map { RunTotals.TestGroup(label: $0.label, counts: $0.counts) }
    let markdown = JobSummary(files: [], tests: results.counts, commit: nil, testGroups: groups)
        .markdown
    #expect(markdown.contains("unit & fast: 1 passed, 0 failed, 0 skipped"))
    #expect(markdown.contains("smoke: 0 passed, 1 failed, 0 skipped"))
}

@Test func matchingCasesInDifferentGroupsBothContributeToTheTotalCard() throws {
    let xml = Data("<testsuite><testcase name=\"same\"/></testsuite>".utf8)
    let results = try TestResults(merging: [
        TestResults(junitXML: xml, label: "unit"), TestResults(junitXML: xml, label: "smoke"),
    ])
    let html = TestsPage(title: "Kit", results: results).html
    #expect(html.contains("2 passed · 0 failed · 0 skipped"))
    #expect(results.groups.map(\.counts.total) == [1, 1])
}

@Test func groupFailureLinksRemainUniqueWithInterleavedInputs() throws {
    let xml = Data(
        "<testsuite><testcase name=\"same\"><failure message=\"broken\"/></testcase></testsuite>"
            .utf8)
    let results = try TestResults(merging: [
        TestResults(junitXML: xml, label: "unit"), TestResults(junitXML: xml, label: "smoke"),
        TestResults(junitXML: xml, label: "unit"),
    ])
    let html = TestsPage(title: "Kit", results: results).html
    for index in results.cases.indices {
        #expect(html.components(separatedBy: "id=\"failure-\(index)\"").count == 2)
        #expect(html.components(separatedBy: "href=\"#failure-\(index)\"").count == 2)
    }
}

@Test func emptyResultsShowNoTestResultsMessage() {
    #expect(page([]).contains("<p>No test results are available for this run.</p>"))
}

@Test func failedCaseWithoutDetailsOmitsPreElement() {
    let html = page([testCase("PathTests", "fails()", .failed(message: "Boom", details: ""))])

    #expect(html.contains("<p>Boom</p>"))
    #expect(!html.contains("<pre>"))
}

@Test func skippedReasonIsEscaped() {
    let html = page([
        testCase("FieldTests", "onLinux()", .skipped(message: "Needs <Linux> & macOS"))
    ])

    #expect(html.contains(#"<span class="reason">Needs &lt;Linux&gt; &amp; macOS</span>"#))
}

@Test func headerIncludesCommitSubjectAndHistoryTabWhenProvided() {
    let html = TestsPage(
        title: "Kit",
        results: TestResults(cases: []),
        run: ReportHeader(commit: "abcdef123456", subject: "Fix bug", historyPath: "history.html")
    ).html

    #expect(html.contains("abcdef1"))
    #expect(html.contains("Fix bug"))
    #expect(html.contains(#"<a href="history.html">History</a>"#))
}
