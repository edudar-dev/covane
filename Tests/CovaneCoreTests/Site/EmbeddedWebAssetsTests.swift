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
            #expect(script.contains("--header-height"))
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

        @Test func embeddedHistoryDatesScriptIsComplete() {
            let script = EmbeddedWebAssets.Scripts.historyDates
            #expect(script.hasPrefix("(() => {"))
            #expect(script.hasSuffix("})();"))
            #expect(script.contains("time[datetime]"))
        }

        @Test func embeddedChartTooltipScriptIsComplete() {
            let script = EmbeddedWebAssets.Scripts.chartTooltip
            #expect(script.hasPrefix("(() => {"))
            #expect(script.hasSuffix("})();"))
            #expect(script.contains("trend-tooltip"))
            #expect(script.contains("delayMilliseconds = 300"))
            #expect(script.contains("gapPixels = 10"))
        }

        @Test func embeddedSeriesRescalingScriptIsComplete() {
            let script = EmbeddedWebAssets.Scripts.seriesRescaling
            #expect(script.hasPrefix("(() => {"))
            #expect(script.hasSuffix("})();"))
            #expect(script.contains("trend-scales"))
            #expect(script.contains("pageshow"))
        }

        @Test func embeddedStylesheetConcatenatesAllSectionsInOrder() throws {
            let css = EmbeddedWebAssets.stylesheet
            #expect(css.hasPrefix(":root {"))
            #expect(css.hasSuffix("}"))

            let expectedMarkers = [
                "@media (prefers-color-scheme: dark)",
                ".page-header",
                ".source-page main",
                ".minimap",
                ".index-page main",
                ".coverage-trend",
                ".history-page main",
                ".trend-tooltip",
                ".tests-page main",
                ".test-filters",
                ".has-regions.compact .row",
                "@media (max-width: 560px)",
                ".index-page.has-regions .row",
            ]
            var searchStart = css.startIndex
            for marker in expectedMarkers {
                let range = try #require(
                    css.range(of: marker, range: searchStart..<css.endIndex),
                    "Missing or out-of-order CSS marker: \(marker)"
                )
                searchStart = range.upperBound
            }
        }

        @Test func siteStylesheetMatchesEmbeddedStylesheet() {
            #expect(SiteStylesheet.contents == EmbeddedWebAssets.stylesheet)
        }

    }
}
