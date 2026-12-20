import Foundation
import Testing

@testable import CovaneCore

extension Site {
    /// The Files section of the Coverage page: its heading controls and structure.
    @Suite struct FilesSectionTests {
        private let regionFiles = [
            FileTotals(
                relativePath: "Kit/a.swift", lines: LineSummary(count: 10, covered: 9),
                regions: CoverageCount(total: 4, covered: 3))
        ]

        private func html(_ files: [FileTotals]) -> String {
            IndexPage(title: "Kit", files: files, tests: nil, commit: nil).html
                .withCompactHTMLLayout
        }

        @Test func legendFilterAndCompactControlSitBesideTheFilesHeading() throws {
            let html = html(regionFiles)

            let head = try #require(html.range(of: #"<div class="files-head">"#))
            let heading = try #require(html.range(of: #"<h2 id="files-heading">Files</h2>"#))
            let legend = try #require(html.range(of: #"<p class="legend">"#))
            let filter = try #require(html.range(of: #"<input id="filter""#))
            let compact = try #require(html.range(of: #"<input id="compact""#))
            let columns = try #require(html.range(of: #"<div class="row columns""#))
            #expect(head.lowerBound < heading.lowerBound)
            #expect(heading.lowerBound < legend.lowerBound)
            #expect(legend.lowerBound < filter.lowerBound)
            #expect(filter.lowerBound < compact.lowerBound)
            #expect(compact.lowerBound < columns.lowerBound)
        }

        @Test func theHeadingColumnsAndModulesBelongToOneLabelledSection() throws {
            let html = html(regionFiles)

            let section = try #require(
                html.range(of: #"<section class="files" aria-labelledby="files-heading">"#))
            let modules = try #require(html.range(of: #"<div class="modules">"#))
            let end = try #require(
                html.range(of: "</section>", range: modules.upperBound..<html.endIndex))
            #expect(section.upperBound <= modules.lowerBound)
            #expect(html[modules.upperBound..<end.lowerBound].contains(#"<details class="module""#))
        }
    }
}
