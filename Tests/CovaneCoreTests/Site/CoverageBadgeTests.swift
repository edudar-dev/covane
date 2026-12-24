import Foundation
import Testing

@testable import CovaneCore

private let highFill = "#73cfaa"
private let mediumFill = "#eabb67"
private let lowFill = "#ff9b8c"
private let noDataFill = "#a9b4be"

private func run(covered: Int, total: Int, regions: CoverageCount? = nil) -> RunTotals {
    RunTotals(
        commit: "abc1234", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
        files: [
            FileTotals(
                relativePath: "Core/Model.swift",
                lines: LineSummary(count: total, covered: covered), regions: regions)
        ])
}

private let combinedBadge = "badge.svg"
private let lineBadge = "badge-lines.svg"
private let regionBadge = "badge-regions.svg"

private func badge(
    _ name: String, showing run: RunTotals?, thresholds: CoverageThresholds = .defaults
) throws -> String {
    let files = CoverageBadge.files(showing: run, thresholds: thresholds)
    return try #require(files.first { $0.path == name }).contents
}

/// The fills of the figure and of the rule under it.
private func valueFills(of svg: String) -> [Substring] {
    let pattern =
        /<rect x="[0-9]+" y="18"[^>]* fill="(#[0-9a-f]+)"|font-weight="bold"[^>]* fill="(#[0-9a-f]+)"/
    return svg.matches(of: pattern).compactMap { $0.1 ?? $0.2 }
}

/// The value of `token` in the stylesheet's dark theme.
private func darkThemeColour(_ token: String) throws -> Substring {
    let dark = try #require(SiteStylesheet.contents.firstRange(of: "(prefers-color-scheme: dark)"))
    let declaration = try Regex("\(token):\\s*(#[0-9a-f]+);", as: (Substring, Substring).self)
    return try #require(SiteStylesheet.contents[dark.upperBound...].firstMatch(of: declaration)).1
}

/// Where each text starts and ends, in the order they are drawn.
private func textSpans(of svg: String) -> [Range<Int>] {
    svg.matches(of: /<text x="([0-9]+)" y="14" textLength="([0-9]+)"/).compactMap {
        guard let start = Int($0.1), let length = Int($0.2) else { return nil }
        return start..<(start + length)
    }
}

private func width(of svg: String) throws -> Int {
    let match = try #require(svg.firstMatch(of: /<svg[^>]* width="([0-9]+)"/))
    return try #require(Int(match.1))
}

@Suite struct CoverageBadgeTests {
    @Test func thereIsACombinedBadgeAndOneForEachMetric() {
        let files = CoverageBadge.files(showing: nil)

        #expect(files.map(\.path) == [combinedBadge, lineBadge, regionBadge])
    }

    @Test func combinedBadgeColoursEachMetricByItsOwnTier() throws {
        let totals = run(covered: 95, total: 100, regions: CoverageCount(total: 100, covered: 80))

        let svg = try badge(combinedBadge, showing: totals)

        #expect(svg.contains("<title>coverage: lines 95.0%, regions 80.0%</title>"))
        // Both rules are drawn first, then both figures.
        let fills = [highFill, mediumFill, highFill, mediumFill]
        #expect(valueFills(of: svg) == fills.map { $0[...] })
    }

    @Test func combinedBadgeSaysNoDataOnlyForTheMetricTheRunLacks() throws {
        let svg = try badge(combinedBadge, showing: run(covered: 95, total: 100))

        #expect(svg.contains("<title>coverage: lines 95.0%, regions no data</title>"))
        let fills = [highFill, noDataFill, highFill, noDataFill]
        #expect(valueFills(of: svg) == fills.map { $0[...] })
    }

    @Test func combinedBadgeSetsItsTextsSideBySide() throws {
        let totals = run(covered: 95, total: 100, regions: CoverageCount(total: 100, covered: 80))

        let svg = try badge(combinedBadge, showing: totals)

        let spans = textSpans(of: svg)
        // "lines", "95.0%", "regions", "80.0%" at their Georgia widths.
        #expect(spans.map(\.count) == [25, 41, 40, 43])
        #expect(zip(spans, spans.dropFirst()).allSatisfy { $0.upperBound < $1.lowerBound })
        let lastEnd = try #require(spans.last).upperBound
        #expect(try width(of: svg) > lastEnd)
    }

    @Test func regionBadgeShowsTheRegionShareInItsOwnTierColour() throws {
        let totals = run(covered: 95, total: 100, regions: CoverageCount(total: 100, covered: 80))

        let svg = try badge(regionBadge, showing: totals)

        #expect(svg.contains("<title>region coverage: 80.0%</title>"))
        #expect(svg.contains(#"textLength="87" lengthAdjust="spacingAndGlyphs""#))
        #expect(valueFills(of: svg) == [mediumFill[...], mediumFill[...]])
    }

    @Test func regionThresholdsAreTheConfiguredOnes() throws {
        let totals = run(covered: 95, total: 100, regions: CoverageCount(total: 100, covered: 80))
        let thresholds = try CoverageThresholds(high: 96, medium: 90)

        let svg = try badge(regionBadge, showing: totals, thresholds: thresholds)

        #expect(valueFills(of: svg) == [lowFill[...], lowFill[...]])
    }

    @Test func regionBadgeOfARunWithoutRegionsSaysNoData() throws {
        let svg = try badge(regionBadge, showing: run(covered: 95, total: 100))

        #expect(svg.contains("<title>region coverage: no data</title>"))
        #expect(valueFills(of: svg) == [noDataFill[...], noDataFill[...]])
    }

    @Test(arguments: [
        (900, "90.0%", highFill), (899, "89.9%", mediumFill),
        (750, "75.0%", mediumFill), (749, "74.9%", lowFill),
    ])
    func badgeShowsThePercentageInItsTierColour(covered: Int, text: String, fill: String) throws {
        let svg = try badge(lineBadge, showing: run(covered: covered, total: 1000))

        #expect(svg.contains(">\(text)</text>"))
        #expect(valueFills(of: svg) == [fill[...], fill[...]])
    }

    @Test func badgeColourFollowsTheConfiguredThresholds() throws {
        let thresholds = try CoverageThresholds(high: 80, medium: 60)

        let svg = try badge(
            lineBadge, showing: run(covered: 8, total: 10), thresholds: thresholds)

        #expect(valueFills(of: svg) == [highFill[...], highFill[...]])
    }

    @Test func badgeCarriesItsFullTextForAssistiveTechnology() throws {
        let svg = try badge(lineBadge, showing: run(covered: 934, total: 1000))

        #expect(svg.contains(#"role="img" aria-label="line coverage: 93.4%""#))
        #expect(svg.contains("<title>line coverage: 93.4%</title>"))
    }

    @Test(arguments: [
        nil,
        RunTotals(
            unavailableBecause: "The package tests failed", commit: "abc1234", subject: nil,
            date: Date(timeIntervalSince1970: 1_796_000_000)),
    ])
    func badgeWithoutCoverageSaysNoDataInGrey(run: RunTotals?) throws {
        let svg = try badge(lineBadge, showing: run)

        #expect(svg.contains(">no data</text>"))
        #expect(svg.contains("<title>line coverage: no data</title>"))
        #expect(valueFills(of: svg) == [noDataFill[...], noDataFill[...]])
    }

    @Test func badgeForIncompleteRunSaysNoDataInGrey() throws {
        let incomplete = RunTotals(
            commit: "abc1234", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [
                FileTotals(
                    relativePath: "Core/Model.swift", lines: LineSummary(count: 100, covered: 95))
            ], incompleteCoverage: true)

        let svg = try badge(lineBadge, showing: incomplete)

        #expect(svg.contains(">no data</text>"))
        #expect(svg.contains("<title>line coverage: no data</title>"))
        #expect(valueFills(of: svg) == [noDataFill[...], noDataFill[...]])
    }

    @Test func longerValueMakesAWiderBadge() throws {
        let short = try badge(lineBadge, showing: run(covered: 5, total: 100))
        let long = try badge(lineBadge, showing: run(covered: 100, total: 100))

        #expect(try width(of: long) > width(of: short))
    }

    @Test(arguments: [(900, "--hit"), (800, "--partial"), (100, "--miss")])
    func badgeTierColoursAreTheStylesheetsDarkTheme(covered: Int, token: String) throws {
        let svg = try badge(lineBadge, showing: run(covered: covered, total: 1000))
        let colour = try darkThemeColour(token)

        #expect(valueFills(of: svg) == [colour, colour])
    }

    @Test func badgeCarriesTheReportsLogo() throws {
        let logo = try TemplateRenderer.embedded.render("partials/covane-logo", with: .object([:]))

        #expect(try badge(lineBadge, showing: nil).contains(logo))
    }

    @Test(arguments: [
        (run(covered: 970, total: 1000), "97.0%", 40),
        (run(covered: 111, total: 1000), "11.1%", 35),
        (nil, "no data", 50),
    ])
    func badgeSizesEachTextByItsGeorgiaWidth(run: RunTotals?, value: String, length: Int) throws {
        let svg = try badge(lineBadge, showing: run)

        #expect(svg.contains(#"textLength="72" lengthAdjust="spacingAndGlyphs""#))
        #expect(
            svg.contains(
                #"textLength="\#(length)" lengthAdjust="spacingAndGlyphs" font-weight="bold""#))
        #expect(svg.contains(">\(value)</text>"))
    }

    @Test(arguments: [nil, run(covered: 934, total: 1000)])
    func badgeIsWellFormedSVG(run: RunTotals?) {
        for file in CoverageBadge.files(showing: run) {
            #expect(throws: Never.self) { try ReportIcon(svg: Data(file.contents.utf8)) }
        }
    }
}
