import CovaneCore
import Testing

extension Options {
    @Suite struct HistoryOptionsTests {
        private let required = ["--runs", "site/tests", "--output", "site/tests/index.html"]

        @Test func historyReadsTheRequiredOptionsAndDefaultsTheTitle() throws {
            let options = try HistoryOptions(arguments: required)

            #expect(options.runsFolder == "site/tests")
            #expect(options.outputPath == "site/tests/index.html")
            #expect(options.title == "Coverage")
        }

        @Test func historyReadsTheTitle() throws {
            #expect(try HistoryOptions(arguments: required + ["--title", "Kit"]).title == "Kit")
        }

        @Test func historyRejectsAnUnknownOption() {
            #expect(throws: ReportOptionsError.unknownOption("--export")) {
                try HistoryOptions(arguments: required + ["--export", "e.json"])
            }
        }

        @Test func historyRejectsAnOptionWithoutItsValue() {
            #expect(throws: ReportOptionsError.missingValue(option: "--title")) {
                try HistoryOptions(arguments: required + ["--title"])
            }
        }

        @Test func historyRejectsAMissingRequiredOption() {
            #expect(throws: ReportOptionsError.missingOption("--output")) {
                try HistoryOptions(arguments: ["--runs", "site/tests"])
            }
        }

    }
}
