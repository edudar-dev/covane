import Foundation
import Testing

@testable import CovaneCore

extension Coverage {
    @Suite struct RegionSummaryTests {
        private let covered = CoverageCount(total: 4, covered: 3)
        private let earlierCovered = CoverageCount(total: 4, covered: 2)

        private func file(_ path: String, regions: CoverageCount?) -> FileTotals {
            FileTotals(
                relativePath: path, lines: LineSummary(count: 10, covered: 9), regions: regions)
        }

        private func summary(_ files: [FileTotals], baseline: [FileTotals]? = nil) -> String {
            let earlier = baseline.map {
                RunTotals(commit: nil, date: Date(timeIntervalSince1970: 0), tests: nil, files: $0)
            }
            return JobSummary(files: files, tests: nil, commit: nil, baseline: earlier).markdown
        }

        private func sourcePage(regions: CoverageCount?) -> String {
            SourcePage(
                relativePath: "Kit/A.swift", siteTitle: "Kit", hasTestsPage: false, source: "",
                coverage: [], regions: regions
            ).html
        }

        @Test func theSummaryStatesTheRunsRegionCoverage() {
            let markdown = summary([file("Kit/A.swift", regions: covered)])
            #expect(markdown.contains("\nRegion coverage: **75.0%** (3 of 4 regions).\n"))
        }

        private var mixedModules: [FileTotals] {
            [file("Kit/A.swift", regions: covered), file("Tool/B.swift", regions: nil)]
        }

        @Test func theModuleTableGivesRegionsTheSameColumnsAsLines() {
            let markdown = summary(mixedModules)
            #expect(
                markdown.contains(
                    "| Module | Line coverage | Missed | Lines | Region coverage | Missed | Regions |\n"
                        + "| --- |" + String(repeating: " ---: |", count: 6) + "\n"))
            #expect(markdown.contains("| Kit | 90.0% | 1 | 10 | 75.0% | 1 | 4 |"))
        }

        @Test func aModuleWithoutRegionsHasDashesInItsRegionColumns() {
            #expect(summary(mixedModules).contains("| Tool | 90.0% | 1 | 10 | – | – | – |"))
        }

        @Test func withABaselineBothMetricsHaveAChangeColumn() {
            let markdown = summary(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: earlierCovered)])
            #expect(
                markdown.contains(
                    "| Module | Line coverage | Change | Missed | Lines "
                        + "| Region coverage | Change | Missed | Regions |"))
            #expect(markdown.contains("| Kit | 90.0% | 0.0 | 1 | 10 | 75.0% | +25.0 | 1 | 4 |"))
        }

        @Test func aModuleWhoseBaselineHadNoRegionsIsNewInTheTable() {
            let markdown = summary(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: nil)])
            #expect(markdown.contains("| 75.0% | new | 1 | 4 |"))
        }

        @Test func aSummaryWithoutRegionDataLeavesThemOut() {
            #expect(!summary([file("Kit/A.swift", regions: nil)]).contains("Region"))
        }

        @Test func theSummaryRegionLineShowsTheChangeSinceTheBaseline() {
            let markdown = summary(
                [file("Kit/A.swift", regions: covered)],
                baseline: [file("Kit/A.swift", regions: earlierCovered)])
            #expect(markdown.contains("(3 of 4 regions), +25.0 since the baseline."))
        }

        @Test func aSourcePageHeaderShowsItsRegionCoverageAndMissedRegions() {
            let html = sourcePage(regions: covered)
            #expect(html.contains(#"<p class="value percent medium">75.0%</p>"#))
            #expect(html.contains("3 of 4 regions · 1 missed"))
        }

        @Test func aSourcePageWithoutRegionDataLeavesThemOut() {
            #expect(!sourcePage(regions: nil).contains("regions"))
        }

        @Test func theSiteGivesEachSourcePageItsFilesRegions() throws {
            let json = """
                {"type": "llvm.coverage.json.export", "version": "3.0.1", "data": [{"files": [
                {"filename": "/checkout/Sources/Kit/A.swift", "segments": [],
                 "summary": {"regions": {"count": 4, "covered": 3}}}]}]}
                """
            let site = try CoverageSite(
                export: CoverageExport(json: Data(json.utf8)),
                sourceRoots: [SourceRoot(folder: "/checkout/Sources")],
                title: "Kit", tests: nil, commit: nil, date: Date(timeIntervalSince1970: 0),
                readSource: { _ in "" })
            let page = try #require(site.files.first { $0.path == "coverage/Kit/A.swift.html" })
            #expect(page.contents.contains("3 of 4 regions"))
        }

    }
}
