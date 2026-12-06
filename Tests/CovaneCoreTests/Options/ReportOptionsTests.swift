import CovaneCore
import Testing

extension Options {
    @Suite struct ReportOptionsTests {
        private let required = ["--export", "e.json", "--sources", "src", "--output", "site"]

        @Test func readsTheRequiredOptions() throws {
            let options = try ReportOptions(arguments: required)

            #expect(options.exportPath == "e.json")
            #expect(options.sourceRoots == [SourceRoot(folder: "src")])
            #expect(options.outputFolder == "site")
            #expect(options.summaryPath == nil)
            #expect(options.title == "Coverage")
            #expect(options.commit == nil)
            #expect(options.baselinePath == nil)
            #expect(options.pagesBranch == nil)
            #expect(options.tests == nil)
            #expect(options.junitPaths == [])
        }

        @Test func readsTheOptionalOnesInAnyOrder() throws {
            let options = try ReportOptions(
                arguments: ["--commit", "abc1234", "--skipped", "1", "--summary", "summary.md"]
                    + required
                    + ["--failed", "2", "--title", "Kit coverage", "--tests", "905"])

            #expect(options.summaryPath == "summary.md")
            #expect(options.title == "Kit coverage")
            #expect(options.commit == "abc1234")
            #expect(options.tests == TestCounts(total: 905, failed: 2, skipped: 1))
        }

        @Test func rejectsAnUnknownOption() {
            #expect(throws: ReportOptionsError.unknownOption("--colour")) {
                try ReportOptions(arguments: required + ["--colour", "red"])
            }
        }

        @Test func rejectsAnOptionWithoutItsValue() {
            #expect(throws: ReportOptionsError.missingValue(option: "--commit")) {
                try ReportOptions(arguments: required + ["--commit"])
            }
        }

        @Test func rejectsAMissingRequiredOption() {
            #expect(throws: ReportOptionsError.missingOption("--output")) {
                try ReportOptions(arguments: ["--export", "e.json", "--sources", "src"])
            }
        }

        @Test func withoutAnExportOneIsToBeMade() throws {
            #expect(try ReportOptions(arguments: ["--output", "site"]).exportPath == nil)
        }

        @Test func theSourcesFolderDefaultsToSources() throws {
            #expect(
                try ReportOptions(arguments: ["--output", "site"]).sourceRoots == [
                    SourceRoot(folder: "Sources")
                ])
        }

        @Test func rejectsACountThatIsNotAWholeNumber() {
            #expect(throws: ReportOptionsError.notACount(option: "--failed", value: "two")) {
                try ReportOptions(
                    arguments: required + ["--tests", "3", "--failed", "two", "--skipped", "0"])
            }
        }

        @Test func rejectsSomeButNotAllTestCounts() {
            #expect(throws: ReportOptionsError.partialTestCounts) {
                try ReportOptions(arguments: required + ["--tests", "3"])
            }
        }

        @Test func collectsEveryJUnitFile() throws {
            let options = try ReportOptions(
                arguments: required + ["--junit", "x.xml", "--junit", "x-swift-testing.xml"])

            #expect(options.junitPaths == ["x.xml", "x-swift-testing.xml"])
        }

        @Test func rejectsJUnitTogetherWithTestCounts() {
            #expect(throws: ReportOptionsError.junitWithTestCounts) {
                try ReportOptions(
                    arguments: required + [
                        "--junit", "x.xml", "--tests", "3", "--failed", "0", "--skipped", "0",
                    ])
            }
        }

        @Test func errorsReadAsSentences() {
            #expect(
                ReportOptionsError.missingOption("--sources").description
                    == "--sources is required.")
            #expect(
                CoverageSiteError.sourceChanged(
                    path: "/s/A.swift", sourceLines: 612, coveredLine: 642
                )
                .description
                    == "/s/A.swift has 612 lines but its coverage reaches line 642: "
                    + "the export and the sources come from different builds.")
            #expect(
                CoverageExportError.unsupportedFormat(type: "x", version: "1.0")
                    .description
                    == "Not an llvm-cov export of format 2 or 3 (type x, version 1.0).")
            #expect(
                TestResultsError.malformedXML(line: 3, column: 7).description
                    == "Not well-formed XML (line 3, column 7).")
        }

        @Test func readsTheBaselinePath() throws {
            let options = try ReportOptions(
                arguments: required + ["--baseline", "previous/totals.json"])

            #expect(options.baselinePath == "previous/totals.json")
        }

        @Test func readsTheCommitSubject() throws {
            let options = try ReportOptions(arguments: required + ["--subject", "Fix sorting"])

            #expect(options.subject == "Fix sorting")
        }

        @Test func theCommitSubjectDefaultsToNone() throws {
            #expect(try ReportOptions(arguments: required).subject == nil)
        }

        @Test func readsThePagesBranch() throws {
            let options = try ReportOptions(arguments: required + ["--pages-branch", "gh-pages"])

            #expect(options.pagesBranch == "gh-pages")
        }

        @Test func rejectsABaselineFileTogetherWithAPagesBranch() {
            #expect(throws: ReportOptionsError.baselineWithPagesBranch) {
                try ReportOptions(
                    arguments: required + [
                        "--baseline", "totals.json", "--pages-branch", "gh-pages",
                    ])
            }
        }

        @Test func namedJUnitInputsSeparateLabelFromPath() throws {
            let options = try ReportOptions(
                arguments: required + [
                    "--junit", "unit=unit.xml", "--junit", "smoke=smoke=part.xml",
                ])
            #expect(options.junitInputs.map(\.label) == ["unit", "smoke"])
            #expect(options.junitPaths == ["unit.xml", "smoke=part.xml"])
        }

        @Test func namedJUnitInputsRejectEmptyLabelOrPath() {
            for value in ["", "=unit.xml", "unit="] {
                #expect(throws: ReportOptionsError.invalidJUnitInput(value)) {
                    try JUnitInput(value)
                }
            }
        }

        @Test func readsThePackagePath() throws {
            let options = try ReportOptions(
                arguments: ["--package-path", "TwinPanesKit", "--output", "site"])

            #expect(options.packagePath == "TwinPanesKit")
            #expect(options.exportPath == nil)
        }

        @Test func rejectsExportTogetherWithPackagePath() {
            #expect(throws: ReportOptionsError.exportWithPackagePath) {
                try ReportOptions(
                    arguments: [
                        "--export", "e.json", "--package-path", "TwinPanesKit", "--output", "site",
                    ])
            }
        }

        @Test(arguments: ["TwinPanesKit", "TwinPanesKit/"])
        func theSourcesFolderDefaultsUnderPackagePath(packagePath: String) throws {
            let options = try ReportOptions(
                arguments: ["--package-path", packagePath, "--output", "site"])

            #expect(options.sourceRoots == [SourceRoot(folder: "TwinPanesKit/Sources")])
        }

        @Test func anExplicitSourcesFolderOverridesThePackagePathDefault() throws {
            let options = try ReportOptions(
                arguments: [
                    "--package-path", "TwinPanesKit", "--sources", "CustomSources", "--output",
                    "site",
                ])

            #expect(options.sourceRoots == [SourceRoot(folder: "CustomSources")])
        }

        @Test func sourceRootsSeparateLabelFromFolder() throws {
            let options = try ReportOptions(
                arguments: [
                    "--export", "e.json", "--output", "site",
                    "--sources", "TwinPanesKit/Sources", "--sources", "TwinPanes=TwinPanes",
                ])

            #expect(
                options.sourceRoots == [
                    SourceRoot(folder: "TwinPanesKit/Sources"),
                    SourceRoot(label: "TwinPanes", folder: "TwinPanes"),
                ])
        }

        @Test func sourceRootsRejectEmptyLabelOrFolder() {
            for value in ["", "=Sources", "App="] {
                #expect(throws: ReportOptionsError.invalidSourceRoot(value)) {
                    try SourceRoot(value)
                }
            }
        }

    }
}
