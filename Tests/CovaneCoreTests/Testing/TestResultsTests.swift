import CovaneCore
import Foundation
import Testing

extension TestingSuites {
    @Suite struct TestResultsTests {
        private func fixture() throws -> TestResults {
            let url = try #require(
                Bundle.module.url(forResource: "Fixtures/junit", withExtension: "xml"))
            return try TestResults(junitXML: Data(contentsOf: url))
        }

        /// The fixture's case at `index`, failing the test instead of trapping when it's absent.
        private func fixtureCase(_ index: Int) throws -> TestResults.TestCase {
            let cases = try fixture().cases
            try #require(cases.indices.contains(index))
            return cases[index]
        }

        private func results(_ xml: String) throws -> TestResults {
            try TestResults(junitXML: Data(xml.utf8))
        }

        @Test func countsEveryOutcome() throws {
            #expect(try fixture().counts == TestCounts(total: 5, failed: 2, skipped: 1))
        }

        @Test func readsEachCaseInOrder() throws {
            let cases = try fixture().cases

            #expect(
                cases.map(\.name) == [
                    "joinsComponents()", "rejectsEmpty()", "crashes()", "onlyOnLinux()",
                    "focuses()",
                ])
            #expect(
                try fixtureCase(0)
                    == TestResults.TestCase(
                        suite: "KitTests.PathTests", name: "joinsComponents()", seconds: 0.002,
                        outcome: .passed))
        }

        @Test func aFailureKeepsItsMessageAndText() throws {
            #expect(
                try fixtureCase(1).outcome
                    == .failed(
                        message: #"Expectation failed: (path → "") != "/""#,
                        details: "PathTests.swift:12"))
        }

        @Test func anErrorCountsAsAFailure() throws {
            let crash = try fixtureCase(2)

            #expect(crash.outcome == .failed(message: "Caught error: timedOut", details: ""))
            #expect(crash.seconds == nil)
        }

        @Test func aSkippedCaseKeepsItsMessage() throws {
            #expect(try fixtureCase(3).outcome == .skipped(message: "Needs Linux"))
        }

        @Test func aSingleSuiteRootNamesCasesWithoutAClass() throws {
            let cases = try results(#"<testsuite name="Kit"><testcase name="a()"/></testsuite>"#)
                .cases

            #expect(
                cases == [
                    TestResults.TestCase(suite: "Kit", name: "a()", seconds: nil, outcome: .passed)
                ])
        }

        @Test func mergingKeepsTheCasesOfEveryRun() throws {
            let other = try results(#"<testsuite name="Kit"><testcase name="a()"/></testsuite>"#)
            let merged = TestResults(merging: [try fixture(), other])

            #expect(merged.counts == TestCounts(total: 6, failed: 2, skipped: 1))
            #expect(merged.cases.last?.name == "a()")
        }

        @Test func rejectsMalformedXML() {
            let error = #expect(throws: TestResultsError.self) {
                try results("<testsuites><testsuite></testsuites>")
            }
            if case .malformedXML(let line, let column) = error {
                #expect(line == 1)
                #expect(column > 0)
            } else {
                Issue.record("Expected malformedXML, got \(String(describing: error))")
            }
        }

        @Test func rejectsXMLThatIsNotJUnit() {
            #expect(throws: TestResultsError.notJUnit(root: "html")) {
                try results("<html></html>")
            }
        }

        @Test func labelledJUnitMergesMatchingGroupsInFirstSeenOrder() throws {
            let xml = Data(#"<testsuite><testcase name="one"/></testsuite>"#.utf8)
            let merged = TestResults(merging: [
                try TestResults(junitXML: xml, label: "unit"),
                try TestResults(junitXML: xml, label: "smoke"),
                try TestResults(junitXML: xml, label: "unit"),
            ])
            #expect(merged.groups.map(\.label) == ["unit", "smoke"])
            #expect(merged.groups.map(\.counts.total) == [2, 1])
            #expect(merged.counts.total == 3)
        }

        @Test func unlabelledJUnitKeepsOneGroupAcrossFiles() throws {
            let merged = TestResults(merging: [try fixture(), try fixture()])
            #expect(merged.groups.count == 1)
            #expect(merged.groups.first?.label == nil)
            #expect(merged.groups.first?.counts == TestCounts(total: 10, failed: 4, skipped: 2))
        }

        @Test func groupAndTotalSecondsSumCaseDurationsWhenRecorded() throws {
            let timed = Data(
                #"<testsuite><testcase name="a" time="0.25"/><testcase name="b" time="1.25"/></testsuite>"#
                    .utf8)
            let untimed = Data(#"<testsuite><testcase name="c"/></testsuite>"#.utf8)
            let merged = TestResults(merging: [
                try TestResults(junitXML: timed, label: "unit"),
                try TestResults(junitXML: untimed, label: "smoke"),
            ])

            #expect(merged.groups[0].seconds == 1.5)
            #expect(merged.groups[1].seconds == nil)
            #expect(merged.seconds == 1.5)
        }

        @Test func parsesCommentsCDATAAndEntitiesWithoutFoundationXML() throws {
            let xml = """
                <?xml version="1.0" encoding="UTF-8"?>
                <!-- leading comment -->
                <testsuite name='Kit'>
                  <testcase name="a &amp; b" time="0.1">
                    <failure message='&lt;bad&gt; &apos;x&apos; &#x26; &#33;'><![CDATA[line 1 <raw> & untouched]]></failure>
                  </testcase>
                </testsuite>
                """
            let parsed = try results(xml)

            #expect(
                parsed.cases == [
                    TestResults.TestCase(
                        suite: "Kit",
                        name: "a & b",
                        seconds: 0.1,
                        outcome: .failed(
                            message: "<bad> 'x' & !",
                            details: "line 1 <raw> & untouched"))
                ])
        }

        @Test func rejectsUnclosedCDATAAndTrailingContent() {
            #expect(throws: TestResultsError.self) {
                try results(
                    "<testsuite><testcase name=\"a\"><failure><![CDATA[oops</failure></testcase></testsuite>"
                )
            }
            #expect(throws: TestResultsError.self) {
                try results("<testsuite/>extra")
            }
        }

        @Test func acceptsLeadingUTF8BOM() throws {
            let parsed = try results(
                "\u{FEFF}<?xml version=\"1.0\" encoding=\"UTF-8\"?><testsuite name=\"Kit\"><testcase name=\"a()\"/></testsuite>"
            )

            #expect(
                parsed.cases == [
                    TestResults.TestCase(suite: "Kit", name: "a()", seconds: nil, outcome: .passed)
                ])
        }

    }
}
