import Testing

@testable import CovaneCore

extension Site {
    @Suite struct EmbeddedWebAssetsTests {
        @Test func embeddedIndexSortFilterScriptIsComplete() {
            let script = EmbeddedWebAssets.Scripts.indexSortFilter
            #expect(script.hasPrefix("(() => {"))
            #expect(script.hasSuffix("})();"))
            #expect(script.contains("button[data-sort]"))
            #expect(script.contains("covane.compact"))
        }

        @Test func embeddedSourceNavigationScriptIsComplete() {
            let script = EmbeddedWebAssets.Scripts.sourceNavigation
            #expect(script.hasPrefix("(() => {"))
            #expect(script.hasSuffix("})();"))
            #expect(script.contains("--source-top-margin"))
            #expect(script.contains("tr.missed, tr.partly"))
        }

        @Test func embeddedTestsFilterScriptIsComplete() {
            let script = EmbeddedWebAssets.Scripts.testsFilter
            #expect(script.hasPrefix("(() => {"))
            #expect(script.hasSuffix("})();"))
            #expect(script.contains(".test-filters"))
            #expect(script.contains("data-group-filter"))
            #expect(script.contains(".package"))
        }

        @Test func embeddedLocalDatesScriptIsComplete() {
            let script = EmbeddedWebAssets.Scripts.localDates
            #expect(script.hasPrefix("(() => {"))
            #expect(script.hasSuffix("})();"))
            #expect(script.contains("time[datetime]"))
        }

        @Test func embeddedHistorySelectionScriptIsComplete() {
            let script = EmbeddedWebAssets.Scripts.historySelection
            #expect(script.hasPrefix("(() => {"))
            #expect(script.hasSuffix("})();"))
            #expect(script.contains("history-readout"))
            #expect(script.contains("aria-valuetext"))
            #expect(script.contains("history-pagination"))
        }

        @Test func embeddedSeriesRescalingScriptIsComplete() {
            let script = EmbeddedWebAssets.Scripts.seriesRescaling
            #expect(script.hasPrefix("(() => {"))
            #expect(script.hasSuffix("})();"))
            #expect(script.contains("trend-scales"))
            #expect(script.contains("pageshow"))
        }

        @Test func embeddedStylesheetIncludesEverySectionInOrder() throws {
            let css = EmbeddedWebAssets.stylesheet
            let sectionMarkers = [
                ":root {", ".page-header {", ".file-head {", ".metrics {",
                ".history {", ".test-summary {", "@media (max-width: 560px)",
            ]
            var start = css.startIndex
            for marker in sectionMarkers {
                let range = try #require(
                    css.range(of: marker, range: start..<css.endIndex),
                    "Missing or out-of-order stylesheet section: \(marker)")
                start = range.upperBound
            }
        }

        @Test func siteStylesheetMatchesEmbeddedStylesheet() {
            let css = EmbeddedWebAssets.stylesheet
            #expect(!css.isEmpty)
            #expect(css.hasSuffix("}"))
            #expect(SiteStylesheet.contents == css)
        }

        @Test func stylesheetRendersNoDataMarkersAndLegendSwatchAsHollowRings() {
            let css = EmbeddedWebAssets.stylesheet
            #expect(css.contains(".trend-unavailable-core { stroke: var(--bg);"))
            #expect(css.contains("pointer-events: none;"))
            #expect(
                css.contains(
                    ".trend-dot.trend-unavailable:is(:hover, .match) + .trend-unavailable-core"))
            #expect(
                css.contains(
                    ".no-data-swatch { width: 8px; height: 8px; border-radius: 50%; "
                        + "border: 1.5px solid var(--muted); background: var(--bg); }"))
        }
    }
}
