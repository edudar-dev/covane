import CovaneCore
import Testing

@Suite struct TimeOptionsTests {
    @Test func keepsCommandArgumentsAfterSeparator() throws {
        let options = try TimeOptions(arguments: [
            "--output", "timing.json", "--group", "unit", "--", "swift", "test", "--help",
        ])
        #expect(options.outputPath == "timing.json")
        #expect(options.groupLabel == "unit")
        #expect(options.command == ["swift", "test", "--help"])
    }

    @Test(arguments: [
        (["--output"], ReportOptionsError.missingValue(option: "--output")),
        (["--", "true"], .missingOption("--output")),
        (["--output", "timing.json", "--"], .missingCommand),
        (["--output", "timing.json"], .missingCommand),
        (["--bogus", "x", "--", "true"], .unknownOption("--bogus")),
    ])
    func rejectsIncompleteOptions(arguments: [String], error: ReportOptionsError) {
        #expect(throws: error) { try TimeOptions(arguments: arguments) }
    }
}
