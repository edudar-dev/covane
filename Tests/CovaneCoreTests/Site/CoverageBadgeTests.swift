import Foundation
import Testing

@testable import CovaneCore

private let highFill = "#73cfaa"
private let mediumFill = "#eabb67"
private let lowFill = "#ff9b8c"
private let noDataFill = "#a9b4be"

private func run(covered: Int, total: Int) -> RunTotals {
    RunTotals(
        commit: "abc1234", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
        files: [
            FileTotals(
                relativePath: "Core/Model.swift",
                lines: LineSummary(count: total, covered: covered))
        ])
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

private func width(of svg: String) throws -> Int {
    let match = try #require(svg.firstMatch(of: /<svg[^>]* width="([0-9]+)"/))
    return try #require(Int(match.1))
}

@Suite struct CoverageBadgeTests {
    @Test func lineBadgeIsNamedForItsMetric() {
        #expect(CoverageBadge.fileName == "badge-lines.svg")
    }

    @Test(arguments: [
        (900, "90.0%", highFill), (899, "89.9%", mediumFill),
        (750, "75.0%", mediumFill), (749, "74.9%", lowFill),
    ])
    func badgeShowsThePercentageInItsTierColour(covered: Int, text: String, fill: String) {
        let svg = CoverageBadge(showing: run(covered: covered, total: 1000)).svg

        #expect(svg.contains(">\(text)</text>"))
        #expect(valueFills(of: svg) == [fill[...], fill[...]])
    }

    @Test func badgeColourFollowsTheConfiguredThresholds() throws {
        let thresholds = try CoverageThresholds(high: 80, medium: 60)

        let svg = CoverageBadge(showing: run(covered: 8, total: 10), thresholds: thresholds).svg

        #expect(valueFills(of: svg) == [highFill[...], highFill[...]])
    }

    @Test func badgeCarriesItsFullTextForAssistiveTechnology() {
        let svg = CoverageBadge(showing: run(covered: 934, total: 1000)).svg

        #expect(svg.contains(#"role="img" aria-label="line coverage: 93.4%""#))
        #expect(svg.contains("<title>line coverage: 93.4%</title>"))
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
        #expect(svg.contains("<title>line coverage: no data</title>"))
        #expect(valueFills(of: svg) == [noDataFill[...], noDataFill[...]])
    }

    @Test func longerValueMakesAWiderBadge() throws {
        let short = CoverageBadge(showing: run(covered: 5, total: 100)).svg
        let long = CoverageBadge(showing: run(covered: 100, total: 100)).svg

        #expect(try width(of: long) > width(of: short))
    }

    @Test(arguments: [(900, "--hit"), (800, "--partial"), (100, "--miss")])
    func badgeTierColoursAreTheStylesheetsDarkTheme(covered: Int, token: String) throws {
        let svg = CoverageBadge(showing: run(covered: covered, total: 1000)).svg
        let colour = try darkThemeColour(token)

        #expect(valueFills(of: svg) == [colour, colour])
    }

    @Test func badgeCarriesTheReportsLogo() throws {
        let logo = try TemplateRenderer.embedded.render("partials/covane-logo", with: .object([:]))

        #expect(CoverageBadge(showing: nil).svg.contains(logo))
    }

    @Test(arguments: [
        (run(covered: 970, total: 1000), "97.0%", 40),
        (run(covered: 111, total: 1000), "11.1%", 35),
        (nil, "no data", 50),
    ])
    func badgeSizesEachTextByItsGeorgiaWidth(run: RunTotals?, value: String, length: Int) {
        let svg = CoverageBadge(showing: run).svg

        #expect(svg.contains(#"textLength="72" lengthAdjust="spacingAndGlyphs""#))
        #expect(
            svg.contains(
                #"textLength="\#(length)" lengthAdjust="spacingAndGlyphs" font-weight="bold""#))
        #expect(svg.contains(">\(value)</text>"))
    }

    @Test(arguments: [nil, run(covered: 934, total: 1000)])
    func badgeIsWellFormedSVG(run: RunTotals?) throws {
        let svg = CoverageBadge(showing: run).svg

        #expect(throws: Never.self) { try ReportIcon(svg: Data(svg.utf8)) }
    }
}
