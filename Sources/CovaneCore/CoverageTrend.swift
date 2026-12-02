import Foundation

/// Coverage over time, including gaps for missing metrics and runs without data.
public struct CoverageTrend: Sendable {
    private let runs: [RunTotals]
    private static let padding = 4.0
    private static let sparklineWidth = 120.0
    private static let sparklineHeight = 32.0
    private static let widestChartWidth = 1000.0
    /// The distance between runs until the chart is full: close, but with each run's dots
    /// easy to point at.
    private static let widestRunSpacing = 80.0
    private static let chartHeight = 160.0
    private static let pointRadius = 2
    private static let unavailableRadius = 3
    /// The least share of coverage the vertical axis spans, so a 0.1-point change isn't
    /// drawn as a cliff.
    private static let minimumSpan = 0.035

    private struct Metric: Sendable {
        let name: String
        let title: String
        let count: @Sendable (RunTotals) -> RunTotals.Lines?

        static let lines = Metric(name: "lines", title: "Lines", count: { $0.lines })
        static let regions = Metric(name: "regions", title: "Regions", count: { $0.regions })
        static let branches = Metric(name: "branches", title: "Branches", count: { $0.branches })
        static let conditions = Metric(
            name: "conditions", title: "Conditions", count: { $0.conditions })
    }

    /// One recorded value and where it is drawn.
    private struct Point {
        let run: RunTotals
        let count: RunTotals.Lines
        let x: Double
        let y: Double

        var coordinates: String {
            "\(CoverageTrend.number(x)),\(CoverageTrend.number(y))"
        }
    }

    /// Where a run without data is marked.
    private struct NoDataDot {
        let run: RunTotals
        let x: Double
        let y: Double

        var coordinates: String {
            "\(CoverageTrend.number(x)),\(CoverageTrend.number(y))"
        }
    }

    /// Where runs and fractions covered fall inside an SVG of a given size.
    private struct Plot {
        let width: Double
        let height: Double
        let runCount: Int
        var axis: ClosedRange<Double>
        /// False when no run has a value, so the axis is only a placeholder.
        let plotsValues: Bool

        func x(ofRun index: Int) -> Double {
            let plotWidth = width - CoverageTrend.padding * 2
            return CoverageTrend.padding
                + (runCount == 1
                    ? plotWidth / 2 : Double(index) / Double(runCount - 1) * plotWidth)
        }

        func y(of fraction: Double) -> Double {
            CoverageTrend.padding
                + (axis.upperBound - fraction) / (axis.upperBound - axis.lowerBound)
                * (height - CoverageTrend.padding * 2)
        }
    }

    /// Accepts runs in any order; points are ordered by date, then commit.
    public init(runs: [RunTotals]) {
        self.runs = runs.sorted { ($0.date, $0.commit ?? "") < ($1.date, $1.commit ?? "") }
    }

    /// A compact line-only chart; empty when no runs were supplied.
    public var sparkline: String {
        guard !runs.isEmpty else { return "" }
        return sparkline(of: .lines)
    }

    /// A compact region-only chart; empty when no run recorded regions.
    public var regionSparkline: String {
        guard !fractions(of: [.regions]).isEmpty else { return "" }
        return sparkline(of: .regions)
    }

    private func sparkline(of metric: Metric) -> String {
        let plot = plot(
            width: Self.sparklineWidth, height: Self.sparklineHeight, fitting: [metric])
        let segments = segments(of: metric, in: plot)
        let loneDots = segments.filter { $0.count == 1 }.joined().map { point in
            #"<circle class="trend-\#(metric.name)" cx="\#(Self.number(point.x))" cy="\#(Self.number(point.y))" r="\#(Self.pointRadius)"/>"#
        }
        let noData = noDataDots(of: metric, in: plot)
        let missing = noData.map { dot in
            #"<circle class="trend-unavailable" cx="\#(Self.number(dot.x))" cy="\#(Self.number(dot.y))" r="\#(Self.unavailableRadius)"><title>\#(escapingHTML(Self.label(of: dot.run))) · No coverage data</title></circle>"#
        }
        return svg(
            plot, attributes: #"role="img""#,
            contents: Self.polylines(segments, through: noData, of: metric) + loneDots.joined()
                + missing.joined())
    }

    /// Lines and any recorded region, branch and condition series, with a percentage axis, a
    /// marker on every recorded value and no-data markers; empty when no runs were
    /// supplied. Runs sit a fixed distance apart until they fill the width available.
    public var chart: String {
        guard !runs.isEmpty else { return "" }
        let metrics = [Metric.lines, .regions, .branches, .conditions]
        let plot = plot(width: chartWidth, height: Self.chartHeight, fitting: metrics)
        let series = metrics.map { seriesMarkup($0, in: plot) }
        let unmeasured = unmeasuredDots(among: metrics, in: plot).map(Self.marker)
        let values = axisValues(in: plot)
        // Stretched only when the page is narrower than the runs need; strokes and dots
        // don't scale, so they keep their shape.
        let drawing = svg(
            plot, attributes: #"preserveAspectRatio="none" role="group""#,
            contents: series.joined() + unmeasured.joined())
        return #"<div class="trend-plot">"#
            + #"<div class="trend-values">\#(Self.valueLabels(values, in: plot))</div>"#
            + #"<div class="trend-area">\#(Self.gridLines(values, in: plot))"#
            + #"<div class="trend-data" style="width: min(100%, \#(Self.number(naturalWidth))px)">"#
            + drawing + "</div></div></div>" + scalesMarkup(of: metrics, from: plot)
    }

    /// The metric's lines and dots, grouped so the legend can hide them together; empty
    /// when it was never measured.
    private func seriesMarkup(_ metric: Metric, in plot: Plot) -> String {
        let segments = segments(of: metric, in: plot)
        guard !segments.isEmpty else { return "" }
        let noData = noDataDots(of: metric, in: plot)
        let contents =
            Self.polylines(segments, through: noData, of: metric)
            + segments.joined().map { Self.marker($0, of: metric) }.joined()
            + noData.map(Self.marker).joined()
        return #"<g data-series="\#(metric.name)">\#(contents)</g>"#
    }

    private static func marker(_ noData: NoDataDot) -> String {
        dot(
            x: noData.x, y: noData.y, style: "trend-unavailable",
            title: title(of: noData.run, showing: "No coverage data"))
    }

    /// The width at which runs sit `widestRunSpacing` apart; a lone run gets one space.
    private var naturalWidth: Double {
        Double(max(runs.count - 1, 1)) * Self.widestRunSpacing + Self.padding * 2
    }

    private var chartWidth: Double {
        min(naturalWidth, Self.widestChartWidth)
    }

    private var unavailableRuns: [(index: Int, run: RunTotals)] {
        runs.enumerated().filter { $0.element.unavailable != nil }.map { ($0.offset, $0.element) }
    }

    /// The metric's value at its last measurement before a run; nil if it had none.
    private func fraction(of metric: Metric, before index: Int) -> Double? {
        runs[..<index].reversed().lazy.compactMap { Self.recorded(metric, in: $0) }.first
            .map(Self.fraction)
    }

    private static func recorded(_ metric: Metric, in run: RunTotals) -> RunTotals.Lines? {
        guard run.unavailable == nil, let count = metric.count(run), count.total > 0 else {
            return nil
        }
        return count
    }

    /// The runs without data that none of the metrics was measured before.
    private func unmeasuredRuns(among metrics: [Metric]) -> [(index: Int, run: RunTotals)] {
        unavailableRuns.filter { index, _ in
            metrics.allSatisfy { fraction(of: $0, before: index) == nil }
        }
    }

    /// A run without data keeps the metric where it was last measured.
    private func noDataDots(of metric: Metric, in plot: Plot) -> [NoDataDot] {
        unavailableRuns.compactMap { index, run in
            fraction(of: metric, before: index).map { prior in
                NoDataDot(run: run, x: plot.x(ofRun: index), y: plot.y(of: prior))
            }
        }
    }

    /// Runs without data and with nothing measured before them sit at zero.
    private func unmeasuredDots(among metrics: [Metric], in plot: Plot) -> [NoDataDot] {
        unmeasuredRuns(among: metrics).map { index, run in
            NoDataDot(run: run, x: plot.x(ofRun: index), y: plot.y(of: 0))
        }
    }

    /// Fractions covered that the metrics plot, widened to the minimum span and kept
    /// inside 0...1; nil when they plot nothing.
    private func axis(fitting metrics: [Metric]) -> ClosedRange<Double>? {
        var fractions = fractions(of: metrics)
        if !fractions.isEmpty, !unmeasuredRuns(among: metrics).isEmpty { fractions.append(0) }
        return Self.axis(spanning: fractions)
    }

    private func fractions(of metrics: [Metric]) -> [Double] {
        runs.flatMap { run in
            metrics.compactMap { Self.recorded($0, in: run).map(Self.fraction) }
        }
    }

    private static func axis(spanning fractions: [Double]) -> ClosedRange<Double>? {
        guard let low = fractions.min(), let high = fractions.max() else { return nil }
        let extra = max(0, minimumSpan - (high - low)) / 2
        let upper = min(1, high + extra)
        let lower = max(0, min(low - extra, upper - minimumSpan))
        return lower...upper
    }

    private func plot(width: Double, height: Double, fitting metrics: [Metric]) -> Plot {
        let axis = axis(fitting: metrics)
        return Plot(
            width: width, height: height, runCount: runs.count, axis: axis ?? 0...1,
            plotsValues: axis != nil)
    }

    /// The metric's points, split wherever a run lacks it.
    private func segments(of metric: Metric, in plot: Plot) -> [[Point]] {
        var segments: [[Point]] = []
        var points: [Point] = []
        for (index, run) in runs.enumerated() {
            if let count = Self.recorded(metric, in: run) {
                points.append(
                    Point(
                        run: run, count: count, x: plot.x(ofRun: index),
                        y: plot.y(of: Self.fraction(count))))
            } else if !points.isEmpty {
                segments.append(points)
                points = []
            }
        }
        if !points.isEmpty { segments.append(points) }
        return segments
    }

    /// A line through each segment, and a dashed bridge across each gap between two,
    /// passing through the gap's no-data dots.
    private static func polylines(
        _ segments: [[Point]], through noData: [NoDataDot], of metric: Metric
    ) -> String {
        let bridges = zip(segments, segments.dropFirst()).compactMap { earlier, later in
            earlier.last.flatMap { from in
                later.first.map { to in
                    let between = noData.filter { $0.x > from.x && $0.x < to.x }
                    let points = [from.coordinates] + between.map(\.coordinates) + [to.coordinates]
                    return
                        #"<polyline class="trend-\#(metric.name) trend-gap" points="\#(points.joined(separator: " "))"/>"#
                }
            }
        }
        let lines = segments.filter { $0.count > 1 }.map { segment in
            #"<polyline class="trend-\#(metric.name)" points="\#(segment.map(\.coordinates).joined(separator: " "))"/>"#
        }
        return bridges.joined() + lines.joined()
    }

    /// A dot whose title names the run and the value, for pointers and screen readers.
    private static func marker(_ point: Point, of metric: Metric) -> String {
        let summary = LineSummary(count: point.count.total, covered: point.count.covered)
        let value =
            "\(metric.title) \(summary.percentText) "
            + "(\(groupingDigits(summary.covered)) of \(groupingDigits(summary.count)))"
        return dot(
            x: point.x, y: point.y, style: "trend-\(metric.name)",
            title: title(of: point.run, showing: value))
    }

    /// The run and what its dot shows, with the commit message on a line of its own.
    private static func title(of run: RunTotals, showing value: String) -> String {
        let message = run.subject.flatMap { $0.isEmpty ? nil : "\n\($0)" } ?? ""
        return "\(label(of: run)) · \(value)\(message)"
    }

    /// A zero-length path with round caps: unlike a circle, it stays round when the
    /// chart is stretched.
    private static func dot(x: Double, y: Double, style: String, title: String) -> String {
        #"<path class="\#(style) trend-dot" d="M\#(number(x)),\#(number(y))h0">"#
            + "<title>\(escapingHTML(title))</title></path>"
    }

    private func svg(_ plot: Plot, attributes: String, contents: String) -> String {
        #"<svg class="coverage-trend" viewBox="0 0 \#(Self.number(plot.width)) \#(Self.number(plot.height))" \#(attributes) aria-label="Coverage history"><title>Coverage history</title>\#(contents)</svg>"#
    }

    /// The top, middle and bottom of the axis; none when nothing is plotted. The axis
    /// fits the plotted values rather than starting at 0%, so readers need them.
    private func axisValues(in plot: Plot) -> [Double] {
        guard plot.plotsValues else { return [] }
        let middle = (plot.axis.lowerBound + plot.axis.upperBound) / 2
        return [plot.axis.upperBound, middle, plot.axis.lowerBound]
    }

    /// Every choice of the recorded series, keyed by their names in order, for the
    /// legend's script; empty with fewer than two, when there is nothing to refit.
    private func scalesMarkup(of metrics: [Metric], from drawn: Plot) -> String {
        let recorded = metrics.filter { !fractions(of: [$0]).isEmpty }
        guard recorded.count > 1 else { return "" }
        // The dots at zero stay whichever series show, so every axis has to reach them.
        let zeroDots: [Double] = unmeasuredRuns(among: metrics).isEmpty ? [] : [0]
        let choices = recorded.reduce([[Metric]]([[]])) { choices, metric in
            choices + choices.map { $0 + [metric] }
        }
        let scales = choices.compactMap { shown -> (String, SeriesRescaling.Scale)? in
            guard !shown.isEmpty,
                let axis = Self.axis(spanning: fractions(of: shown) + zeroDots)
            else { return nil }
            var refitted = drawn
            refitted.axis = axis
            let scale = SeriesRescaling.Scale(
                transform: Self.transform(from: drawn, to: refitted),
                values: axisValues(in: refitted).map(Self.percent))
            return (shown.map(\.name).joined(separator: " "), scale)
        }
        return SeriesRescaling.markup(Dictionary(uniqueKeysWithValues: scales))
    }

    /// Both axes are linear, so one vertical scale and shift moves every point.
    private static func transform(from drawn: Plot, to refitted: Plot) -> String {
        let stretch = span(of: drawn.axis) / span(of: refitted.axis)
        let shift =
            padding * (1 - stretch)
            + (refitted.axis.upperBound - drawn.axis.upperBound) / span(of: refitted.axis)
            * (drawn.height - padding * 2)
        let format = { (value: Double) in
            String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), value)
        }
        return "matrix(1 0 0 \(format(stretch)) 0 \(format(shift)))"
    }

    private static func span(of axis: ClosedRange<Double>) -> Double {
        axis.upperBound - axis.lowerBound
    }

    /// HTML across the whole chart, so the grid reaches the edge before the runs do.
    private static func gridLines(_ values: [Double], in plot: Plot) -> String {
        values.map { value in
            #"<span class="trend-grid" style="top: \#(number(plot.y(of: value)))px"></span>"#
        }.joined()
    }

    /// HTML rather than SVG text, which would be squeezed with the chart on a phone.
    private static func valueLabels(_ values: [Double], in plot: Plot) -> String {
        values.map { value in
            #"<span class="trend-value" style="top: \#(number(plot.y(of: value)))px">"#
                + "\(percent(value))</span>"
        }.joined()
    }

    /// The short commit, or the month and day for a run without one.
    private static func label(of run: RunTotals) -> String {
        if let commit = run.commit, !commit.isEmpty {
            return String(commit.prefix(PublishedLayout.shortCommitLength))
        }
        return String(
            run.date.formatted(.iso8601).dropFirst(yearPrefixLength).prefix(monthDayLength))
    }

    /// The lengths of `2026-` and `12-01` in an ISO 8601 date.
    private static let yearPrefixLength = 5
    private static let monthDayLength = 5

    private static func fraction(_ count: RunTotals.Lines) -> Double {
        Double(count.covered) / Double(count.total)
    }

    private static func percent(_ fraction: Double) -> String {
        String(format: "%.1f%%", locale: Locale(identifier: "en_US_POSIX"), fraction * 100)
    }

    private static func number(_ value: Double) -> String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
