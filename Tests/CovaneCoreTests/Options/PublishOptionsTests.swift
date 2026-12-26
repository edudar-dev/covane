import CovaneCore
import Foundation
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

        @Test func publishBundleReadsMetadataAndResolvesPaths() throws {
            let json = """
                {
                  "title": "Kit",
                  "pagesRef": "covane-data",
                  "published": null,
                  "remote": "upstream",
                  "testsOutcome": "failure",
                  "reportOutcome": "skipped",
                  "junit": [
                    {"label": "unit", "path": "junit/0"},
                    {"label": null, "path": "junit/1/smoke.xml"},
                    {"label": "missing", "path": "junit/2"}
                  ],
                  "timing": "timing.json"
                }
                """
            let metadata = try PublishBundleMetadata(json: Data(json.utf8))
            let parsed = try PublishOptions(arguments: ["--bundle", "build/bundle"])
            let existing: Set<String> = [
                "build/bundle/junit/0",
                "build/bundle/junit/1/smoke.xml",
                "build/bundle/timing.json",
            ]
            let resolved = try parsed.resolved(
                with: metadata,
                fileExists: { path in existing.contains { path.hasSuffix($0) } })

            #expect(resolved.siteFolder.hasSuffix("build/bundle/site"))
            #expect(resolved.pagesRef == (try GitRef("covane-data")))
            #expect(resolved.outputDestination == nil)
            #expect(resolved.remote == "upstream")
            #expect(resolved.title == "Kit")
            #expect(resolved.testsOutcome == .failure)
            #expect(resolved.reportOutcome == .skipped)
            #expect(resolved.junitInputs.count == 2)
            #expect(resolved.junitInputs[0].label == "unit")
            #expect(resolved.junitInputs[0].path.hasSuffix("build/bundle/junit/0"))
            #expect(resolved.junitInputs[1].label == nil)
            #expect(resolved.junitInputs[1].path.hasSuffix("build/bundle/junit/1/smoke.xml"))
            #expect(resolved.testTimingPaths.count == 1)
            #expect(resolved.testTimingPaths[0].hasSuffix("build/bundle/timing.json"))
        }

        @Test func publishBundleExplicitFlagsOverrideMetadata() throws {
            let json = """
                {
                  "title": "Kit",
                  "pagesRef": "covane-data",
                  "published": "build/old-pages",
                  "remote": "upstream",
                  "testsOutcome": "failure",
                  "reportOutcome": "skipped",
                  "junit": [{"label": "unit", "path": "junit/0"}],
                  "timing": "timing.json"
                }
                """
            let metadata = try PublishBundleMetadata(json: Data(json.utf8))
            let parsed = try PublishOptions(arguments: [
                "--bundle", "build/bundle",
                "--site", "custom/site",
                "--output", "s3://covane-bucket/site",
                "--title", "Override",
                "--tests-outcome", "success",
                "--report-outcome", "success",
                "--junit", "smoke=custom/smoke.xml",
                "--test-timing", "custom/timing.json",
                "--test-timing", "custom/browser-timing.json",
            ])
            let resolved = try parsed.resolved(with: metadata, fileExists: { _ in true })

            #expect(resolved.siteFolder == "custom/site")
            #expect(resolved.pagesRef == nil)
            #expect(
                resolved.outputDestination
                    == .s3(bucket: "covane-bucket", prefix: "site", endpointURL: nil))
            #expect(resolved.remote == "origin")
            #expect(resolved.title == "Override")
            #expect(resolved.testsOutcome == .success)
            #expect(resolved.reportOutcome == .success)
            #expect(resolved.junitInputs == [try JUnitInput("smoke=custom/smoke.xml")])
            #expect(
                resolved.testTimingPaths == ["custom/timing.json", "custom/browser-timing.json"])
        }

        @Test func publishBundleWithoutMetadataDefaultsOutcomesToSkipped() throws {
            let parsed = try PublishOptions(arguments: [
                "--bundle", "build/bundle", "--pages-ref", "covane-data",
            ])
            let resolved = try parsed.resolved(with: nil, fileExists: { _ in false })

            #expect(resolved.testsOutcome == .skipped)
            #expect(resolved.reportOutcome == .skipped)
            #expect(resolved.pagesRef == (try GitRef("covane-data")))
        }

        @Test func publishBundleValidatesMissingTargetAndRemoteAfterResolvingMetadata() throws {
            let noTarget = try PublishOptions(arguments: ["--bundle", "build/bundle"])
            #expect(throws: ReportOptionsError.missingPublishTarget) {
                try noTarget.resolved(with: nil, fileExists: { _ in false })
            }

            let remoteOnly = try PublishOptions(arguments: [
                "--bundle", "build/bundle", "--remote", "upstream",
            ])
            let outputOnlyMeta = PublishBundleMetadata(published: "build/pages")
            #expect(throws: ReportOptionsError.remoteWithoutPagesRef) {
                try remoteOnly.resolved(with: outputOnlyMeta, fileExists: { _ in false })
            }
        }

        @Test func publishBundleRejectsInvalidMetadataJSONAndOutcome() throws {
            #expect(throws: PublishBundleMetadataError.self) {
                try PublishBundleMetadata(json: Data("{not json".utf8))
            }

            let badOutcome = PublishBundleMetadata(
                pagesRef: "covane-data", testsOutcome: "broken")
            let parsed = try PublishOptions(arguments: ["--bundle", "build/bundle"])
            #expect(
                throws: PublishBundleMetadataError.invalidOutcome(
                    field: "testsOutcome", value: "broken")
            ) {
                try parsed.resolved(with: badOutcome, fileExists: { _ in false })
            }
        }

        @Test func publishBundleUsesMetadataPublishedDestinationAndValidatesMetadataTargets()
            throws
        {
            let parsed = try PublishOptions(arguments: ["--bundle", "build/bundle"])
            let cloudMeta = PublishBundleMetadata(published: "s3://covane-bucket/site")
            let resolved = try parsed.resolved(with: cloudMeta, fileExists: { _ in false })
            #expect(resolved.pagesRef == nil)
            #expect(
                resolved.outputDestination
                    == .s3(bucket: "covane-bucket", prefix: "site", endpointURL: nil))

            let badRef = PublishBundleMetadata(pagesRef: "bad..ref")
            #expect(throws: PublishBundleMetadataError.self) {
                try parsed.resolved(with: badRef, fileExists: { _ in false })
            }

            let badPublished = PublishBundleMetadata(published: "ftp://example.com/site")
            #expect(throws: PublishBundleMetadataError.self) {
                try parsed.resolved(with: badPublished, fileExists: { _ in false })
            }
        }

        @Test(arguments: ["../secret.xml", "/etc/passwd", "junit/../../escape.xml"])
        func publishBundleRejectsPathsOutsideBundleDirectory(badPath: String) throws {
            let parsed = try PublishOptions(arguments: ["--bundle", "build/bundle"])

            let badJUnit = PublishBundleMetadata(
                pagesRef: "covane-data",
                junit: [PublishBundleMetadata.JUnitEntry(label: "unit", path: badPath)])
            #expect(
                throws: PublishBundleMetadataError.pathOutsideBundle(field: "junit", path: badPath)
            ) {
                try parsed.resolved(with: badJUnit, fileExists: { _ in true })
            }

            let badTiming = PublishBundleMetadata(pagesRef: "covane-data", timing: badPath)
            #expect(
                throws: PublishBundleMetadataError.pathOutsideBundle(
                    field: "timing", path: badPath)
            ) {
                try parsed.resolved(with: badTiming, fileExists: { _ in true })
            }
        }

    }
}
