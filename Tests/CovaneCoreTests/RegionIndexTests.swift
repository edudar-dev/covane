import Foundation
import Testing

@testable import CovaneCore

private let covered = CoverageCount(total: 4, covered: 3)
private let earlierCovered = CoverageCount(total: 4, covered: 2)

private func file(
    _ path: String, regions: CoverageCount?, branches: CoverageCount? = nil
) -> FileTotals {
    FileTotals(
        relativePath: path, lines: LineSummary(count: 10, covered: 9), regions: regions,
        branches: branches)
}

private func index(_ files: [FileTotals], baseline: [FileTotals]? = nil) -> String {
    let earlier = baseline.map {
        RunTotals(commit: nil, date: Date(timeIntervalSince1970: 0), tests: nil, files: $0)
    }
    return IndexPage(title: "Kit", files: files, tests: nil, commit: nil, baseline: earlier).html
}

private let regionCard = #"<h2>Region coverage</h2><p class="value">75.0%</p>"#
private let regionCell =
    #"<span class="regions"><span class="percent medium">75.0%</span> 3/4</span>"#

@Test func theIndexShowsARegionCoverageCardWithItsCounts() {
    let html = index([file("Kit/A.swift", regions: covered)])
    #expect(html.contains(regionCard + #"<p class="detail">3 of 4 regions</p>"#))
}

@Test func moduleAndFileRowsShowTheirRegions() {
    let html = index([file("Kit/A.swift", regions: covered)])
    #expect(html.components(separatedBy: regionCell).count - 1 == 2)
}

@Test func aFileWithoutRegionsShowsADashBesideOthersThatHaveThem() {
    let html = index([
        file("Kit/A.swift", regions: covered), file("Kit/B.swift", regions: nil),
    ])
    #expect(html.contains(#"<span class="regions">–</span>"#))
}

@Test func theRegionsColumnComesBeforeBranches() throws {
    let html = index([file("Kit/A.swift", regions: covered, branches: covered)])
    let regions = try #require(html.range(of: #"<span class="regions">Regions</span>"#))
    let branches = try #require(html.range(of: #"<span class="branches">Branches</span>"#))
    #expect(regions.upperBound == branches.lowerBound)
    #expect(html.contains(#"<body class="index-page has-regions has-branches">"#))
}

@Test func theRegionCardLeadsTheSecondRow() {
    let html = index([file("Kit/A.swift", regions: covered, branches: covered)])
    #expect(
        html.contains(
            #"aria-label="Additional coverage"><article class="card"><h2>Region coverage</h2>"#))
}

@Test func anExportWithoutRegionsLeavesNoTraceOfThem() {
    let html = index([file("Kit/A.swift", regions: nil)])
    #expect(!html.contains("Region"))
    #expect(!html.contains("has-regions"))
}

@Test func theRegionCardShowsItsChangeSinceTheBaseline() {
    let html = index(
        [file("Kit/A.swift", regions: covered)],
        baseline: [file("Kit/A.swift", regions: earlierCovered)])
    #expect(html.contains(#"<span class="change up">+25.0</span> since baseline · 3 of 4 regions"#))
}

@Test func theRegionCardIsNewWhenTheBaselineHasNoRegions() {
    let html = index(
        [file("Kit/A.swift", regions: covered)], baseline: [file("Kit/A.swift", regions: nil)])
    #expect(html.contains(#"<span class="change new">new</span> since baseline · 3 of 4 regions"#))
}
