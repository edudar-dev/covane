import CovaneCore
import Testing

extension Options {
    @Suite struct PublishOptionsTests {
        private let required = ["--site", "build/site", "--pages-branch", "gh-pages"]

        @Test func publishReadsTheRequiredOptionsAndDefaultsTheRest() throws {
            let options = try PublishOptions(arguments: required)

            #expect(options.siteFolder == "build/site")
            #expect(options.pagesRef == (try GitRef("gh-pages")))
            #expect(options.outputDestination == nil)
            #expect(options.remote == "origin")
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

        @Test func publishRejectsAMissingTarget() {
            #expect(throws: ReportOptionsError.missingPublishTarget) {
                try PublishOptions(arguments: ["--site", "build/site"])
            }
        }

        @Test(arguments: [
            ("gh-pages", "refs/heads/gh-pages"),
            ("refs/covane/pages", "refs/covane/pages"),
        ])
        func publishReadsPagesRefAndRemote(input: String, expectedFullRef: String) throws {
            let options = try PublishOptions(arguments: [
                "--site", "build/site", "--pages-ref", input, "--remote", "upstream",
            ])

            #expect(options.pagesRef?.fullRef == expectedFullRef)
            #expect(options.remote == "upstream")
        }

        @Test(arguments: [
            ("build/pages/", PublishDestination.directory("build/pages")),
            (
                "s3://covane-bucket/site",
                PublishDestination.s3(bucket: "covane-bucket", prefix: "site", endpointURL: nil)
            ),
        ])
        func publishReadsOutputDestinationWithoutPagesRef(
            input: String, expected: PublishDestination
        ) throws {
            let options = try PublishOptions(arguments: ["--site", "build/site", "--output", input])

            #expect(options.pagesRef == nil)
            #expect(options.outputDestination == expected)
        }

        @Test func publishAcceptsPagesRefTogetherWithOutput() throws {
            let options = try PublishOptions(arguments: required + ["--output", "build/pages"])

            #expect(options.pagesRef == (try GitRef("gh-pages")))
            #expect(options.outputDestination == .directory("build/pages"))
        }

        @Test func publishRejectsPagesBranchTogetherWithPagesRef() {
            #expect(throws: ReportOptionsError.pagesBranchWithPagesRef) {
                try PublishOptions(arguments: required + ["--pages-ref", "refs/covane/pages"])
            }
        }

        @Test(arguments: [
            ["--site", "build/site", "--remote", "upstream"],
            ["--site", "build/site", "--output", "build/pages", "--remote", "upstream"],
        ])
        func publishRejectsRemoteWithoutPagesRef(arguments: [String]) {
            #expect(throws: ReportOptionsError.remoteWithoutPagesRef) {
                try PublishOptions(arguments: arguments)
            }
        }

        @Test func publishRejectsInvalidPagesRefAndInvalidOutput() {
            #expect(throws: GitRefError.invalid("bad..ref")) {
                try PublishOptions(arguments: ["--site", "build/site", "--pages-ref", "bad..ref"])
            }
            #expect(throws: PublishDestinationError.unsupportedScheme("ftp")) {
                try PublishOptions(arguments: [
                    "--site", "build/site", "--output", "ftp://example.com/site",
                ])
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
