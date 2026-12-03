import Testing

@testable import CovaneCore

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
