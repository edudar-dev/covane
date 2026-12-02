import CovaneCore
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

@Test func theHeadlineCountsEveryOutcome() {
    let html = page([
        testCase("PathTests", "joins()"), failing,
        testCase("FieldTests", "onLinux()", .skipped(message: "")),
    ])

    #expect(html.contains("3 tests: 1 passed, 1 failed, 1 skipped"))
}

@Test func aSingleTestIsNotPlural() {
    #expect(page([testCase("PathTests", "joins()")]).contains("1 test: 1 passed"))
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
