import CovaneCore
import Testing

extension Options {
    @Suite struct PublishOptionsTests {
        private let required = ["--site", "build/site", "--pages-branch", "gh-pages"]

        @Test func publishReadsTheRequiredOptionsAndDefaultsTheRest() throws {
            let options = try PublishOptions(arguments: required)

            #expect(options.siteFolder == "build/site")
            #expect(options.pagesBranch == "gh-pages")
            #expect(options.title == "Coverage")
            #expect(options.commit == nil)
            #expect(options.subject == nil)
            #expect(options.testsOutcome == .success)
            #expect(options.reportOutcome == .success)
            #expect(options.runsToKeep == PublishedLayout.defaultRunsToKeep)
        }

        @Test func publishReadsTheOptionalOptions() throws {
            let options = try PublishOptions(
                arguments: required + [
                    "--title", "Kit", "--commit", "abc1234", "--subject", "Fix it",
                    "--tests-outcome", "failure", "--report-outcome", "skipped", "--runs-to-keep",
                    "5",
                ])

            #expect(options.title == "Kit")
            #expect(options.commit == "abc1234")
            #expect(options.subject == "Fix it")
            #expect(options.testsOutcome == .failure)
            #expect(options.reportOutcome == .skipped)
            #expect(options.runsToKeep == 5)
        }

        @Test func publishRejectsAnUnknownOption() {
            #expect(throws: ReportOptionsError.unknownOption("--export")) {
                try PublishOptions(arguments: required + ["--export", "e.json"])
            }
        }

        @Test func publishRejectsAnOptionWithoutItsValue() {
            #expect(throws: ReportOptionsError.missingValue(option: "--commit")) {
                try PublishOptions(arguments: required + ["--commit"])
            }
        }

        @Test func publishRejectsAMissingSite() {
            #expect(throws: ReportOptionsError.missingOption("--site")) {
                try PublishOptions(arguments: ["--pages-branch", "gh-pages"])
            }
        }

        @Test func publishRejectsAMissingPagesBranch() {
            #expect(throws: ReportOptionsError.missingOption("--pages-branch")) {
                try PublishOptions(arguments: ["--site", "build/site"])
            }
        }

        @Test func publishRejectsAnOutcomeGitHubDoesNotName() {
            #expect(throws: ReportOptionsError.notAnOutcome(option: "--tests-outcome", value: "ok"))
            {
                try PublishOptions(arguments: required + ["--tests-outcome", "ok"])
            }
        }

        @Test(arguments: ["0", "-1", "many"])
        func publishRejectsARunCountBelowOne(count: String) {
            #expect(throws: ReportOptionsError.notPositive(option: "--runs-to-keep", value: count))
            {
                try PublishOptions(arguments: required + ["--runs-to-keep", count])
            }
        }

    }
}
