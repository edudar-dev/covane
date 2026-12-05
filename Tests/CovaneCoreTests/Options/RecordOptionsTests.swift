import CovaneCore
import Testing

extension Options {
    @Suite struct RecordOptionsTests {
        @Test func recordOptionsParsesRequiredOptionsAndCommand() throws {
            let options = try RecordOptions(arguments: [
                "--output", "build/smoke/launch.xml",
                "--suite", "smoke",
                "--name", "App launch",
                "--",
                "/usr/local/bin/app", "--smoke-test", "--help",
            ])

            #expect(options.outputPath == "build/smoke/launch.xml")
            #expect(options.suite == "smoke")
            #expect(options.name == "App launch")
            #expect(options.classname == nil)
            #expect(options.command == ["/usr/local/bin/app", "--smoke-test", "--help"])
        }

        @Test func recordOptionsParsesOptionalClassname() throws {
            let options = try RecordOptions(arguments: [
                "--output", "out.xml",
                "--suite", "smoke",
                "--name", "launch",
                "--classname", "App.Smoke",
                "--",
                "/usr/bin/true",
            ])

            #expect(options.classname == "App.Smoke")
            #expect(options.command == ["/usr/bin/true"])
        }

        @Test func recordOptionsAllowsSeparatorAsOptionValueBeforeRealSeparator() throws {
            let options = try RecordOptions(arguments: [
                "--output", "out.xml",
                "--suite", "smoke",
                "--name", "--",
                "--",
                "/bin/echo", "--", "hello",
            ])

            #expect(options.name == "--")
            #expect(options.command == ["/bin/echo", "--", "hello"])
        }

        @Test(arguments: [
            (["--suite", "s", "--name", "n", "--", "true"], "--output"),
            (["--output", "out.xml", "--name", "n", "--", "true"], "--suite"),
            (["--output", "out.xml", "--suite", "s", "--", "true"], "--name"),
        ])
        func recordOptionsRejectsMissingRequiredOption(arguments: [String], missing: String) {
            #expect(throws: ReportOptionsError.missingOption(missing)) {
                try RecordOptions(arguments: arguments)
            }
        }

        @Test func recordOptionsRejectsMissingSeparatorOrCommand() {
            #expect(throws: ReportOptionsError.missingCommand) {
                try RecordOptions(arguments: ["--output", "out.xml", "--suite", "s", "--name", "n"])
            }
            #expect(throws: ReportOptionsError.missingCommand) {
                try RecordOptions(arguments: [
                    "--output", "out.xml", "--suite", "s", "--name", "n", "--",
                ])
            }
        }

        @Test func recordOptionsRejectsUnknownOptionAndMissingValue() {
            #expect(throws: ReportOptionsError.unknownOption("--bogus")) {
                try RecordOptions(arguments: [
                    "--bogus", "x", "--output", "out.xml", "--suite", "s", "--name", "n", "--",
                    "true",
                ])
            }
            #expect(throws: ReportOptionsError.missingValue(option: "--output")) {
                try RecordOptions(arguments: ["--output"])
            }
        }

    }
}
