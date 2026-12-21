import Foundation
import Testing

@testable import CovaneCore

private let clangFilePath = "/checkout/Sources/Native/demo.c"

extension Coverage {
    @Suite struct BranchCoverageTests {
        /// A clang export (built with `-fcoverage-mapping -fcoverage-mcdc`) of one C file whose
        /// two decisions have two conditions each: 5 of 8 branch outcomes ran, and 1 of the 4
        /// conditions is covered by MC/DC. Segments are cut to the file's bounds.
        private let clangExport = """
            {"type": "llvm.coverage.json.export", "version": "3.0.1", "data": [{"files": [
            {"filename": "\(clangFilePath)",
             "segments": [[1, 1, 2, true, true, false], [17, 2, 0, false, false, false]],
             "branches": [[4, 9, 4, 14, 2, 0, 0, 0, 6], [4, 18, 4, 23, 1, 1, 0, 0, 6],
                          [7, 9, 7, 14, 0, 1, 0, 0, 6], [7, 18, 7, 23, 0, 1, 0, 0, 6]],
             "mcdc_records": [[4, 9, 4, 23, 1, 1, 0, 0, 5, [false, true]],
                              [7, 9, 7, 23, 0, 1, 0, 0, 5, [false, false]]]}]}]}
            """
        private let clangSource = String(repeating: "int x;\n", count: 17)
        private let clangBranchCount = CoverageCount(total: 8, covered: 5)
        private let clangConditionCount = CoverageCount(total: 4, covered: 1)

        private func clangFile() throws -> FileCoverage {
            try #require(CoverageExport(json: Data(clangExport.utf8)).files.first)
        }

        private func clangSite() throws -> CoverageSite {
            try CoverageSite(
                export: CoverageExport(json: Data(clangExport.utf8)),
                sourceRoots: [SourceRoot(folder: "/checkout/Sources")],
                title: "Kit", tests: nil, commit: nil, date: Date(timeIntervalSince1970: 0),
                readSource: { _ in clangSource })
        }

        private func siteFile(_ site: CoverageSite, _ path: String) throws -> String {
            try #require(site.files.first { $0.path == path }?.contents)
        }

        @Test func branchesAreDecodedFromTheirExportArrays() throws {
            let file = try clangFile()

            #expect(file.branches.count == 4)
            #expect(file.branches[0] == BranchRegion(trueCount: 2, falseCount: 0))
            #expect(file.branches[1] == BranchRegion(trueCount: 1, falseCount: 1))
        }

        @Test func conditionRecordsAreDecodedFromTheirExportArrays() throws {
            let file = try clangFile()

            #expect(
                file.conditionRecords == [
                    ConditionRecord(conditionsCovered: [false, true]),
                    ConditionRecord(conditionsCovered: [false, false]),
                ])
        }

        @Test func eachBranchHasTwoOutcomesAndCountsThoseThatRan() throws {
            #expect(try clangFile().branchCount == clangBranchCount)
        }

        @Test func eachConditionOfADecisionCountsWhenItsPairIsCovered() throws {
            #expect(try clangFile().conditionCount == clangConditionCount)
        }

        @Test func anExportWithoutBranchDataHasNoCounts() throws {
            let json = """
                {"type": "llvm.coverage.json.export", "version": "3.0.1", "data": [{"files": [
                {"filename": "/checkout/Sources/App/A.swift", "segments": [],
                 "branches": [], "mcdc_records": []},
                {"filename": "/checkout/Sources/App/B.swift", "segments": []}]}]}
                """
            let files = try CoverageExport(json: Data(json.utf8)).files

            #expect(files.map(\.branchCount) == [nil, nil])
            #expect(files.map(\.conditionCount) == [nil, nil])
        }

        @Test func countsAddUpAndShowTheirShare() {
            let sum = CoverageCount(adding: [
                CoverageCount(total: 8, covered: 5), CoverageCount(total: 2, covered: 2),
            ])

            #expect(sum == CoverageCount(total: 10, covered: 7))
            #expect(sum.percentText == "70.0%")
            #expect(sum.tier() == .low)
        }

        @Test func theIndexShowsBranchAndConditionColumnsWhenTheExportHasThem() throws {
            let index = try siteFile(clangSite(), "index.html")

            #expect(index.contains(#"<body class="index-page has-branches has-conditions">"#))
            #expect(index.contains(#"<span class="branches">Branches</span>"#))
            #expect(index.contains(#"<span class="conditions">Conditions</span>"#))
            #expect(
                index.contains(
                    #"<span class="branches"><span class="percent low">62.5%</span> 5/8"#))
            #expect(
                index.contains(
                    #"<span class="conditions"><span class="percent low">25.0%</span> 1/4"#))
        }

        @Test func aModuleAddsUpItsFilesBranchesAndAFileWithoutShowsADash() {
            let files = [
                FileTotals(
                    relativePath: "Native/a.c", lines: LineSummary(count: 1, covered: 1),
                    branches: CoverageCount(total: 8, covered: 5)),
                FileTotals(
                    relativePath: "Native/b.c", lines: LineSummary(count: 1, covered: 1),
                    branches: CoverageCount(total: 2, covered: 2)),
                FileTotals(relativePath: "Native/c.c", lines: LineSummary(count: 1, covered: 1)),
            ]
            let html = IndexPage(title: "Kit", files: files, tests: nil, commit: nil).html

            #expect(html.contains(#"<span class="percent low">70.0%</span> 7/10"#))
            #expect(html.contains(#"<span class="branches">–</span>"#))
            #expect(!html.contains("has-conditions"))
        }

        @Test func withoutBranchDataThePagesCarryNoBranchOrConditionParts() throws {
            let files = [
                FileTotals(relativePath: "App/A.swift", lines: LineSummary(count: 2, covered: 1))
            ]
            let html = IndexPage(title: "Kit", files: files, tests: nil, commit: nil).html
            let totals = try RunTotals(commit: nil, date: Date(), tests: nil, files: files).json()
            let summary = JobSummary(files: files, tests: nil, commit: nil).markdown

            #expect(html.contains(#"<body class="index-page">"#))
            #expect(!html.localizedCaseInsensitiveContains("branch"))
            #expect(!html.localizedCaseInsensitiveContains("condition"))
            #expect(!String(decoding: totals, as: UTF8.self).contains("branches"))
            #expect(!String(decoding: totals, as: UTF8.self).contains("conditions"))
            #expect(!summary.localizedCaseInsensitiveContains("branch"))
        }

        @Test func totalsJSONRecordsBranchesAndConditionsWhenPresent() throws {
            let contents = try siteFile(clangSite(), RunTotals.fileName)

            let totals = try RunTotals(json: Data(contents.utf8))
            #expect(totals.branches == RunTotals.Lines(covered: 5, total: 8))
            #expect(totals.conditions == RunTotals.Lines(covered: 1, total: 4))
            #expect(totals.modules[0].branches == RunTotals.Lines(covered: 5, total: 8))
            #expect(totals.modules[0].files[0].conditions == RunTotals.Lines(covered: 1, total: 4))
        }

        @Test func totalsFromBeforeBranchesWereRecordedStillRead() throws {
            let old = """
                {"formatVersion": 1, "date": "2026-12-01T08:30:00Z", "lines": {"covered": 1, "total": 2},
                 "modules": [{"name": "App", "lines": {"covered": 1, "total": 2}, "files": []}]}
                """

            let totals = try RunTotals(json: Data(old.utf8))

            #expect(totals.branches == nil)
            #expect(totals.modules[0].conditions == nil)
        }

    }
}
