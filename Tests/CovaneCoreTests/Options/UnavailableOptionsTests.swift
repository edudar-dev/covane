import CovaneCore
import Testing

extension Options {
    @Suite struct UnavailableOptionsTests {
        private let required = [
            "--output", "site/tests/abc1234", "--reason", "Package tests failed",
        ]

        @Test func unavailableReadsTheRequiredOptionsAndDefaultsTheRest() throws {
            let options = try UnavailableOptions(arguments: required)

            #expect(options.outputFolder == "site/tests/abc1234")
            #expect(options.reason == "Package tests failed")
            #expect(options.title == "Coverage")
            #expect(options.commit == nil)
            #expect(options.subject == nil)
        }

        @Test func unavailableReadsTitleCommitAndSubject() throws {
            let options = try UnavailableOptions(
                arguments: required + [
                    "--title", "Kit", "--commit", "abc1234", "--subject", "Fix it",
                ])

            #expect(options.title == "Kit")
            #expect(options.commit == "abc1234")
            #expect(options.subject == "Fix it")
        }

        @Test func unavailableRejectsAnUnknownOption() {
            #expect(throws: ReportOptionsError.unknownOption("--export")) {
                try UnavailableOptions(arguments: required + ["--export", "e.json"])
            }
        }

        @Test func unavailableRejectsAnOptionWithoutItsValue() {
            #expect(throws: ReportOptionsError.missingValue(option: "--commit")) {
                try UnavailableOptions(arguments: required + ["--commit"])
            }
        }

        @Test func unavailableRejectsAMissingReason() {
            #expect(throws: ReportOptionsError.missingOption("--reason")) {
                try UnavailableOptions(arguments: ["--output", "site"])
            }
        }

        @Test func unavailableRejectsAMissingOutput() {
            #expect(throws: ReportOptionsError.missingOption("--output")) {
                try UnavailableOptions(arguments: ["--reason", "Tests failed"])
            }
        }

    }
}
