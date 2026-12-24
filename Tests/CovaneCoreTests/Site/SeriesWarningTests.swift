import Foundation
import Testing

@testable import CovaneCore

@Suite struct SeriesWarningTests {
    /// Blue and pink tiers leave no set of candidates apart from them in the light theme.
    private static let crowded = ["light-high": "#1668dc", "light-low": "#c84b9b"]
    private static let unsolved =
        "the automatic light-branches is too like light-high, "
        + "counting colour-blind vision; set light-branches."

    private func run(branches: Int, unavailable: String? = nil) -> RunTotals {
        let count = LineSummary(count: 4, covered: 2)
        return RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 0), tests: nil,
            files: [
                FileTotals(
                    relativePath: "Demo.swift", lines: count,
                    regions: CoverageCount(total: 4, covered: 2),
                    branches: CoverageCount(total: branches, covered: 0))
            ], unavailable: unavailable)
    }

    private func warnings(
        _ overrides: [String: String], runs: [RunTotals]
    ) throws -> [String] {
        try ReportAppearance(overrides: overrides).seriesWarnings(for: runs)
    }

    @Test func aRecordedSeriesThatCannotBeSetApartIsReported() throws {
        #expect(try warnings(Self.crowded, runs: [run(branches: 2)]) == [Self.unsolved])
    }

    @Test func aSeriesNoRunRecordsIsNotReported() throws {
        #expect(try warnings(Self.crowded, runs: [run(branches: 0)]).isEmpty)
        #expect(
            try warnings(Self.crowded, runs: [run(branches: 2, unavailable: "failed")]).isEmpty)
    }

    /// Violet conditions and a teal tier leave one blue that suits Lines.
    @Test func aClashFallsOnASeriesNoRunRecordsBeforeOneThatIsDrawn() throws {
        let overrides = ["light-conditions": "#6a4fc0", "light-high": "#088298"]
        #expect(try warnings(overrides, runs: [run(branches: 0)]).isEmpty)
    }

    @Test(arguments: [[:], ["hue": "100"], ["light-page": "#fff8c5", "dark-link": "#e9a8e4"]])
    func aSchemeWhoseSeriesStandApartReportsNothing(overrides: [String: String]) throws {
        #expect(try warnings(overrides, runs: [run(branches: 2)]).isEmpty)
    }

    /// With every series set, nothing is chosen, so only `warnings` speaks.
    @Test func coloursTheProjectSetAreLeftToTheirOwnWarnings() throws {
        let appearance = try ReportAppearance(overrides: [
            "light-lines": "#ad4137", "light-regions": "#ad4137", "light-branches": "#ad4137",
        ])
        #expect(!appearance.warnings.isEmpty)
        #expect(appearance.seriesWarnings(for: [run(branches: 2)]).isEmpty)
    }

    /// Tiers, link, conditions and lines take all the candidates but cyan.
    @Test func aClashTheProjectsOwnWarningsNameIsNotRepeated() throws {
        let appearance = try ReportAppearance(overrides: [
            "light-link": "#27408b", "light-high": "#6a4fc0", "light-partial": "#7d5538",
            "light-low": "#86207e", "light-conditions": "#1668dc", "light-lines": "#c84b9b",
        ])
        let alike = appearance.warnings.filter { $0.contains("too alike") }
        #expect(alike.contains { $0.contains("light-regions") || $0.contains("light-branches") })
        for warning in appearance.seriesWarnings(for: [run(branches: 2)]) {
            for reported in alike {
                let roles = reported.split(separator: " ").filter { $0.hasPrefix("light-") }
                #expect(!roles.allSatisfy { warning.contains($0) }, "\(warning)")
            }
        }
    }

    @Test func theSiteCarriesTheWarningsForItsRuns() throws {
        let export = try CoverageExport(
            json: Data(
                """
                {"type": "llvm.coverage.json.export", "version": "3.0.1", "data": [{"files": [{
                  "filename": "/repo/Demo.swift", "segments": [], "branches": [[1, 1, 1, 2, 1, 0, 0, 0, 6]],
                  "summary": {"lines": {"count": 1, "covered": 1},
                    "regions": {"count": 1, "covered": 1}}
                }]}]}
                """.utf8))
        let site = try CoverageSite(
            export: export, sourceRoots: [SourceRoot(label: nil, folder: "/repo")],
            title: "Demo", tests: nil, commit: nil, date: Date(timeIntervalSince1970: 0),
            appearance: ReportAppearance(overrides: Self.crowded)
        ) { _ in "" }
        #expect(site.seriesWarnings == [Self.unsolved])
    }
}
