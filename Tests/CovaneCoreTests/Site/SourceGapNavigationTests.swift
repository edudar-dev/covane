import Testing

@testable import CovaneCore

extension Site {
    /// The previous and next gap controls of a source page (docs/DESIGN.md, D4), their
    /// script and the stylesheet that keeps gaps visible while the reader moves about.
    @Suite struct SourceGapNavigationTests {
        private let covered = LineCoverage(state: .covered, count: 1)
        private let missed = LineCoverage(state: .missed, count: 0)
        private let partly = LineCoverage(
            state: .partlyCovered, count: 1, missedSpans: [ColumnSpan(start: 1, end: nil)])

        private func html(_ coverage: [LineCoverage]) -> String {
            SourcePage(
                relativePath: "Kit/File.swift", siteTitle: "Coverage", hasTestsPage: false,
                source: String(repeating: "x\n", count: coverage.count), coverage: coverage
            ).html
        }

        @Test func theControlsCountEachRunOfMissedOrPartlyCoveredLinesAsOneGap() {
            let html = html([covered, missed, partly, covered, missed, covered])

            #expect(html.contains(#"<p class="gap-count">2 gaps</p>"#))
        }

        @Test func oneGapIsCountedInTheSingular() {
            #expect(html([covered, missed]).contains(#"<p class="gap-count">1 gap</p>"#))
        }

        @Test func theGapCountMatchesTheMinimapMarks() {
            let html = html([missed, covered, partly, covered, missed, missed, covered, partly])

            #expect(html.contains(#"<p class="gap-count">4 gaps</p>"#))
            #expect(html.components(separatedBy: #"class="mark "#).count - 1 == 4)
        }

        @Test func aFileWithNoGapsSaysSoAndHasNoButtons() {
            let html = html([covered, covered])

            #expect(html.contains(#"<p class="gap-count">No gaps</p>"#))
            #expect(!html.contains("data-gap="))
            #expect(!html.contains("has-gaps"))
        }

        @Test func aFileWithNoLinesHasNoGaps() {
            #expect(html([]).contains(#"<p class="gap-count">No gaps</p>"#))
        }

        @Test func theButtonsShowTheirKeysAndStayHiddenUntilTheScriptRuns() {
            let html = html([covered, missed])

            #expect(
                html.contains(
                    #"<button type="button" class="gap-button" data-gap="previous" aria-keyshortcuts="p" hidden>Previous <kbd>P</kbd></button>"#
                ))
            #expect(
                html.contains(
                    #"<button type="button" class="gap-button" data-gap="next" aria-keyshortcuts="n" hidden>Next <kbd>N</kbd></button>"#
                ))
        }

        @Test func theControlsSitBetweenTheHeadingAndTheSourceAsTheirOwnBlock() throws {
            let html = html([covered, missed])

            let totals = try #require(html.range(of: #"class="file-totals""#))
            let bar = try #require(html.range(of: #"<div class="gap-bar""#))
            let source = try #require(html.range(of: #"<table class="source">"#))
            #expect(totals.lowerBound < bar.lowerBound)
            #expect(bar.lowerBound < source.lowerBound)
            #expect(try #require(html.range(of: "<main>")).lowerBound > bar.lowerBound)
        }

        @Test func aFileWithGapsLeavesRoomToScrollItsLastGapToTheTop() {
            #expect(html([covered, missed]).contains(#"class="source-page has-gaps""#))
        }

        @Test func theScriptCountsGapsAsTheViewerMovesThroughTheFile() {
            let script = EmbeddedWebAssets.Scripts.sourceNavigation

            #expect(script.contains(".gap-count"))
            #expect(script.contains("`Gap ${"))
            #expect(script.contains(#"addEventListener("scroll""#))
        }

        @Test func theScriptWiresTheButtonsAndKeysToTheSameMovement() {
            let script = EmbeddedWebAssets.Scripts.sourceNavigation

            #expect(script.contains("button[data-gap]"))
            #expect(script.contains("button.hidden = false"))
            #expect(script.contains("event.key.toLowerCase()"))
        }

        @Test func theScriptDisablesAButtonThatHasNowhereToGo() {
            #expect(EmbeddedWebAssets.Scripts.sourceNavigation.contains(".disabled ="))
        }

        private var css: String { SiteStylesheet.contents }

        @Test func theControlsStayAtTheTopOfTheWindowWhileTheFileScrolls() {
            #expect(css.contains(".gap-bar {"))
            #expect(css.contains("position: sticky; top: 0;"))
            #expect(css.contains("height: var(--gap-bar-height);"))
        }

        @Test func landedRowsClearTheControlsBar() {
            // The script reads the margin as a pixel length, so it is a literal.
            #expect(css.contains("--gap-bar-height: 44px;"))
            #expect(css.contains("--source-top-margin: 56px;"))
        }

        @Test func longLinesScrollInsideTheSourceAreaNotThePage() {
            #expect(css.contains(".source-page main { overflow-x: auto;"))
        }
    }
}
