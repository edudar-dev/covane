import Foundation
import Testing

@testable import CovaneCore

private let highFill = "#167354"
private let mediumFill = "#905611"
private let lowFill = "#ad4137"
private let noDataFill = "#6e6e6e"

private func run(covered: Int, total: Int) -> RunTotals {
    RunTotals(
        commit: "abc1234", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
        files: [
            FileTotals(
                relativePath: "Core/Model.swift",
                lines: LineSummary(count: total, covered: covered))
        ])
}

private func width(of svg: String) throws -> Int {
    let match = try #require(svg.firstMatch(of: /<svg[^>]* width="([0-9]+)"/))
    return try #require(Int(match.1))
}

@Suite struct CoverageBadgeTests {
    @Test(arguments: [
        (900, "90.0%", highFill), (899, "89.9%", mediumFill),
        (750, "75.0%", mediumFill), (749, "74.9%", lowFill),
    ])
    func badgeShowsThePercentageInItsTierColour(covered: Int, text: String, fill: String) {
        let svg = CoverageBadge(showing: run(covered: covered, total: 1000)).svg

        #expect(svg.contains(">\(text)</text>"))
        #expect(svg.contains(#"fill="\#(fill)""#))
    }

    @Test func badgeColourFollowsTheConfiguredThresholds() throws {
        let thresholds = try CoverageThresholds(high: 80, medium: 60)

        let svg = CoverageBadge(showing: run(covered: 8, total: 10), thresholds: thresholds).svg

        #expect(svg.contains(#"fill="\#(highFill)""#))
    }

    @Test func badgeCarriesItsFullTextForAssistiveTechnology() {
        let svg = CoverageBadge(showing: run(covered: 934, total: 1000)).svg

        #expect(svg.contains(#"role="img" aria-label="coverage: 93.4%""#))
        #expect(svg.contains("<title>coverage: 93.4%</title>"))
    }

    @Test(arguments: [
        nil,
        RunTotals(
            unavailableBecause: "The package tests failed", commit: "abc1234", subject: nil,
            date: Date(timeIntervalSince1970: 1_796_000_000)),
    ])
    func badgeWithoutCoverageSaysNoDataInGrey(run: RunTotals?) {
        let svg = CoverageBadge(showing: run).svg

        #expect(svg.contains(">no data</text>"))
        #expect(svg.contains("<title>coverage: no data</title>"))
        #expect(svg.contains(#"fill="\#(noDataFill)""#))
    }

    @Test func longerValueMakesAWiderBadge() throws {
        let short = CoverageBadge(showing: run(covered: 5, total: 100)).svg
        let long = CoverageBadge(showing: run(covered: 100, total: 100)).svg

        #expect(try width(of: long) > width(of: short))
    }

    @Test func badgeSizesEachTextByItsVerdanaWidth() {
        let svg = CoverageBadge(showing: run(covered: 934, total: 1000)).svg

        #expect(svg.contains(#"textLength="50">coverage</text>"#))
        #expect(svg.contains(#"textLength="37">93.4%</text>"#))
    }

    @Test(arguments: [nil, run(covered: 934, total: 1000)])
    func badgeIsWellFormedSVG(run: RunTotals?) throws {
        let svg = CoverageBadge(showing: run).svg

        #expect(throws: Never.self) { try ReportIcon(svg: Data(svg.utf8)) }
    }
}
