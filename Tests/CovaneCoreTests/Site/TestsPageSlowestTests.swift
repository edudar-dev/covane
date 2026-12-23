import Foundation
import Testing

@testable import CovaneCore

#if canImport(JavaScriptCore)
    import JavaScriptCore
#endif

extension Site {
    @Suite struct TestsPageSlowestTests {
        private func testCase(
            _ suite: String, _ name: String, seconds: Double?,
            _ outcome: TestResults.Outcome = .passed
        ) -> TestResults.TestCase {
            TestResults.TestCase(suite: suite, name: name, seconds: seconds, outcome: outcome)
        }

        private func page(_ cases: [TestResults.TestCase]) -> String {
            TestsPage(title: "Kit", results: TestResults(cases: cases)).html
        }

        /// The words of each entry in one summary's list, such as `2 ms joins() PathTests`.
        private func entries(in html: String, scope: String = "all") throws -> [String] {
            let start = try #require(html.range(of: "data-summary-group=\"\(scope)\""))
            let rest = html[start.upperBound...]
            let end = try #require(rest.range(of: "</section>"))
            return rest[..<end.lowerBound].components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { $0.hasPrefix("<li>") }
                .map {
                    $0.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                }
        }

        @Test func theLongestTimesComeFirstInThePageTimeFormat() throws {
            let html = page([
                testCase("Suite", "quick()", seconds: 0.002),
                testCase("Suite", "slowest()", seconds: 75),
                testCase("Suite", "slow()", seconds: 3.39),
            ])

            #expect(
                try entries(in: html) == [
                    "1m 15s slowest() Suite", "3.39 s slow() Suite", "2 ms quick() Suite",
                ])
        }

        @Test func onlyTheFiveLongestAreListed() throws {
            let html = page((1...7).map { testCase("Suite", "t\($0)()", seconds: Double($0)) })

            #expect(
                try entries(in: html).map { $0.components(separatedBy: " ")[2] }
                    == ["t7()", "t6()", "t5()", "t4()", "t3()"])
        }

        @Test func equalTimesAreOrderedBySuiteThenName() throws {
            let html = page([
                testCase("Beta", "a()", seconds: 1),
                testCase("alpha", "b()", seconds: 1),
                testCase("alpha", "a()", seconds: 1),
            ])

            #expect(
                try entries(in: html) == [
                    "1.00 s a() alpha", "1.00 s b() alpha", "1.00 s a() Beta",
                ])
        }

        @Test func casesWithoutARankableTimeAreLeftOut() throws {
            let html = page([
                testCase("Suite", "untimed()", seconds: nil),
                testCase("Suite", "undefined()", seconds: .nan),
                testCase("Suite", "endless()", seconds: .infinity),
                testCase("Suite", "timed()", seconds: 1),
            ])

            #expect(try entries(in: html) == ["1.00 s timed() Suite"])
        }

        @Test func skippedCasesAreLeftOut() throws {
            let html = page([
                testCase("Suite", "skips()", seconds: 9, .skipped(message: "")),
                testCase("Suite", "fails()", seconds: 2, .failed(message: "Boom", details: "")),
            ])

            #expect(try entries(in: html) == ["2.00 s fails() Suite"])
        }

        @Test func aRunWithoutRecordedTimesHasNoList() {
            let html = page([testCase("Suite", "untimed()", seconds: nil)])

            #expect(!html.contains("Slowest tests"))
        }

        @Test func theListSaysTheTimesMayIncludeWaiting() {
            let html = page([testCase("Suite", "timed()", seconds: 1)])

            #expect(html.contains("<h2>Slowest tests</h2>"))
            #expect(html.contains("As reported; may include waiting for the test runner."))
        }

        @Test func entriesWithTheSameNameLeadToTheirOwnRows() {
            let html = page([
                testCase("First", "same()", seconds: 1),
                testCase("Second", "same()", seconds: 2),
            ])

            #expect(html.contains(##"<li><a href="#test-0">"##))
            #expect(html.contains(##"<li><a href="#test-1">"##))
            #expect(html.contains(#"<li class="passed" id="test-0">same()"#))
            #expect(html.contains(#"<li class="passed" id="test-1">same()"#))
        }

        @Test func namesAndSuitesAreEscaped() throws {
            let html = page([testCase("A&B", "compares<T>()", seconds: 1)])

            #expect(try entries(in: html) == ["1.00 s compares&lt;T&gt;() A&amp;B"])
        }

        @Test func eachGroupListsItsOwnCasesAndAllGroupsListsBoth() throws {
            let unit = Data(
                #"<testsuite name="Unit"><testcase name="u" time="1"/></testsuite>"#.utf8)
            let smoke = Data(
                #"<testsuite name="Smoke"><testcase name="s" time="2"/></testsuite>"#.utf8)
            let results = try TestResults(merging: [
                TestResults(junitXML: unit, label: "unit"),
                TestResults(junitXML: smoke, label: "smoke"),
            ])
            let html = TestsPage(title: "Kit", results: results).html

            #expect(try entries(in: html) == ["2.00 s s Smoke", "1.00 s u Unit"])
            #expect(try entries(in: html, scope: "0") == ["1.00 s u Unit"])
            #expect(try entries(in: html, scope: "1") == ["2.00 s s Smoke"])
        }

        @Test func theListShowsOnlyWhereTheRailDoes() throws {
            let css = SiteStylesheet.contents
            let rail = try #require(css.range(of: "@media (min-width: 1360px) {"))

            #expect(css[..<rail.lowerBound].contains(".slowest { display: none;"))
            #expect(css[rail.upperBound...].contains(".slowest { display: block; }"))
        }

        #if canImport(JavaScriptCore)
            @Test(arguments: [(700.0, false), (877.0, true)])
            func theRailStopsStickingWhenItOutgrowsTheWindow(
                height: Double, outgrown: Bool
            ) throws {
                let context = try #require(JSContext())
                context.evaluateScript(
                    """
                    const classes = new Set();
                    const rail = {
                      offsetHeight: \(height),
                      querySelector: () => ({}),
                      classList: { toggle: (name, on) => on ? classes.add(name) : classes.delete(name) }
                    };
                    const document = { querySelector: () => rail };
                    const innerHeight = 900;
                    const addEventListener = () => {};
                    class ResizeObserver {
                      constructor(measure) { this.measure = measure; }
                      observe() { this.measure(); }
                    }
                    """)
                context.evaluateScript(EmbeddedWebAssets.Scripts.testsRailFit)

                let flagged = context.evaluateScript("classes.has('outgrows-window')")
                #expect(context.exception == nil)
                #expect(flagged?.toBool() == outgrown)
            }
        #endif
    }
}
