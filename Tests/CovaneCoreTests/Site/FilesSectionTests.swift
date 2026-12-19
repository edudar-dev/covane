import Foundation
import Testing

@testable import CovaneCore

extension Site {
    /// The Files section of the Coverage page: its heading controls and its table's look.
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

        private var css: String { SiteStylesheet.contents }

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

        @Test func columnHeadingsStayInViewWhileTheRowsScroll() {
            #expect(css.contains(".columns {\n  position: sticky; top: 0;"))
        }

        @Test func onPhonesTheFilterFillsItsOwnRowUnderTheHeading() {
            #expect(css.contains("  .toolbar { flex: 1 1 100%; margin-left: 0; }"))
            #expect(css.contains("  #filter { width: 100%; }"))
        }

        @Test func onPhonesChangesKeepTheirSignAndDropTheArrowForRoom() throws {
            let phone = try #require(css.range(of: "@media (max-width: 560px)"))

            #expect(
                css[phone.upperBound...].contains(
                    ".row .change.up::before, .row .change.down::before { content: none; }"))
        }

        @Test func overallBarsAreThin() {
            #expect(css.contains(".bar { height: 6px;"))
        }

        @Test func theFullCoverageTableReservesRoomForIndentedFileNames() {
            #expect(
                css.contains(
                    ".has-regions.has-branches.has-conditions.has-baseline:not(.compact) { --bar-column: 100px; }"
                ))
        }

        @Test func modulesShowDisclosureChevronsNotPlusAndMinusSigns() {
            #expect(
                css.contains(
                    ".module > summary .name { font-weight: 650; display: flex; align-items: center;"
                ))
            #expect(css.contains(".module > summary .name::before"))
            #expect(
                css.contains(
                    ".module[open] > summary .name::before { transform: rotate(45deg) translateY(-2px); }"
                ))
        }

        @Test func nestedFileRowsDrawTheirParentGuide() {
            #expect(css.contains(".module > .row.file:last-child { background-size: 1px 50%; }"))
            #expect(css.contains(".module > .row.file .name::before {"))
        }

        @Test func moduleRowsAreHeavierThanFileRows() {
            #expect(css.contains(".module > summary .name { font-weight: 650;"))
        }

        @Test func changesCarryAnArrowSoTheyReadWithoutColour() {
            #expect(css.contains(#".row .change.up::before { content: "↑""#))
            #expect(css.contains(#".row .change.down::before { content: "↓""#))
        }
    }
}
