import CovaneCore
import Foundation
import Testing

extension TestingSuites {
    @Suite struct JUnitWriterTests {
        @Test func junitWriterEncodesPassingRunAndRoundTripsThroughTestResults() throws {
            let xml = JUnitWriter.xml(
                for: JUnitWriter.RecordedCase(
                    suite: "smoke",
                    name: "App launch",
                    seconds: 0.425,
                    exitStatus: 0,
                    standardOutput: "ready\n",
                    standardError: ""
                ))

            let results = try TestResults(junitXML: Data(xml.utf8), label: "smoke")
            #expect(results.counts == TestCounts(total: 1, failed: 0, skipped: 0))
            #expect(
                results.cases == [
                    TestResults.TestCase(
                        suite: "smoke", name: "App launch", seconds: 0.425, outcome: .passed)
                ])
            #expect(xml.contains("<system-out>ready\n</system-out>"))
            #expect(!xml.contains("<system-err>"))
            #expect(!xml.contains("<failure"))
        }

        @Test func junitWriterEncodesFailingRunWithClassnameAndOutputAndRoundTrips() throws {
            let xml = JUnitWriter.xml(
                for: JUnitWriter.RecordedCase(
                    suite: "smoke",
                    name: "CLI check",
                    classname: "Smoke.CLI",
                    seconds: 1.5,
                    exitStatus: 2,
                    standardOutput: "step 1\n",
                    standardError: "boom\n"
                ))

            let results = try TestResults(junitXML: Data(xml.utf8), label: "smoke")
            #expect(results.counts == TestCounts(total: 1, failed: 1, skipped: 0))
            #expect(
                results.cases == [
                    TestResults.TestCase(
                        suite: "Smoke.CLI",
                        name: "CLI check",
                        seconds: 1.5,
                        outcome: .failed(
                            message: "Command exited with status 2", details: "boom\nstep 1")
                    )
                ])
            #expect(xml.contains("<system-out>step 1\n</system-out>"))
            #expect(xml.contains("<system-err>boom\n</system-err>"))
        }

        @Test func junitWriterEscapesXMLCharactersAndStripsInvalidControlChars() throws {
            let xml = JUnitWriter.xml(
                for: JUnitWriter.RecordedCase(
                    suite: #"a & "b""#,
                    name: "<check> & 'quote'",
                    seconds: 0.01,
                    exitStatus: 1,
                    standardOutput: "ok\u{001B}[32m\u{0000}\u{0007}\t\n",
                    standardError: "err <tag> & ]]> end",
                    failureMessage: "bad \"msg\" & <tag>\nline2"
                ))

            let results = try TestResults(junitXML: Data(xml.utf8), label: "smoke")
            #expect(results.counts == TestCounts(total: 1, failed: 1, skipped: 0))
            let testCase = try #require(results.cases.first)
            #expect(testCase.suite == #"a & "b""#)
            #expect(testCase.name == "<check> & 'quote'")
            if case .failed(let message, let details) = testCase.outcome {
                #expect(message == "bad \"msg\" & <tag>\nline2")
                #expect(details.contains("err <tag> & ]]> end"))
                #expect(details.contains("ok[32m"))
            } else {
                Issue.record("Expected failed outcome")
            }
        }

        @Test func junitWriterOutputRendersOnTestsPageForPassingAndFailingGroups() throws {
            let passXML = JUnitWriter.xml(
                for: JUnitWriter.RecordedCase(
                    suite: "smoke", name: "App launch", seconds: 0.25, exitStatus: 0,
                    standardOutput: "launched"))
            let failXML = JUnitWriter.xml(
                for: JUnitWriter.RecordedCase(
                    suite: "smoke", name: "Export check", seconds: 0.1, exitStatus: 1,
                    standardError: "missing file"))

            let merged = TestResults(merging: [
                try TestResults(junitXML: Data(passXML.utf8), label: "smoke"),
                try TestResults(junitXML: Data(failXML.utf8), label: "smoke"),
            ])
            let html = TestsPage(title: "Demo", results: merged).html

            #expect(html.contains("App launch"))
            #expect(html.contains("Export check"))
            #expect(html.contains("Command exited with status 1"))
            #expect(html.contains("missing file"))
        }

    }
}
