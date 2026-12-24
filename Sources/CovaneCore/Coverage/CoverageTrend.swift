import Foundation

/// Coverage over time, including gaps for missing metrics and runs without data.
public struct CoverageTrend: Sendable {
    private let runs: [RunTotals]
    private static let padding = 4.0
    private static let sparklineWidth = 120.0
    private static let sparklineHeight = 32.0
    private static let widestChartWidth = 1000.0
    /// The narrowest width the plot shrinks to on a phone (320 px viewport minus page
    /// padding, axis column, gap and `--end-label-room`), so labels that could overlap
    /// there are still moved apart.
    private static let narrowestPlotWidth = 160.0
    /// The distance between runs until the chart is full: close, but with each run's dots
    /// easy to point at.
    private static let widestRunSpacing = 80.0
    private static let chartHeight = 160.0
    private static let pointRadius = 2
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
        static let all = [lines, regions, branches, conditions]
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

    /// A series' name and where it is written: beside its line's end, at `top`.
    private struct EndLabel {
        let metric: Metric
        let x: Double
        let top: Double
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
        self.init(
            oldestFirst: runs.sorted { ($0.date, $0.commit ?? "") < ($1.date, $1.commit ?? "") })
    }

    /// Preserves the history page’s folder-based ordering for tied dates.
    init(oldestFirst: [RunTotals]) {
        self.runs = oldestFirst
    }

    /// The names of the series that any run has a value for.
    var recordedSeries: Set<String> {
        Set(Metric.all.filter { !fractions(of: [$0]).isEmpty }.map(\.name))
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
        // Runs without data only break the line, so they don't widen the axis: a sparkline
        // is too small for the chart's marks.
        let plot = plot(
            width: Self.sparklineWidth, height: Self.sparklineHeight,
            axis: Self.axis(spanning: fractions(of: [metric])))
        let segments = segments(of: metric, in: plot)
        let highlightedPoints =
            segments.filter { $0.count == 1 }.flatMap { $0 }
            + (segments.last.flatMap { $0.count > 1 ? $0.last : nil }.map { [$0] } ?? [])
        let dots = highlightedPoints.map { point in
            TemplateValue.object([
                "x": .string(Self.number(point.x)),
                "y": .string(Self.number(point.y)),
            ])
        }
        let context: TemplateValue = [
            "width": .string(Self.number(plot.width)),
            "height": .string(Self.number(plot.height)),
            "metric": .string(metric.name),
            "pointRadius": .string(String(Self.pointRadius)),
            "lines": .array(Self.linePoints(segments).map(TemplateValue.string)),
            "dots": .array(dots),
            "areas": .array(
                Self.areaPoints(segments, bottom: plot.height).map(TemplateValue.string)),
        ]
        return TemplateRenderer.embedded.renderEmbedded("sparkline", with: context)
    }

    /// Lines and any recorded region, branch and condition series, with a percentage axis, a
    /// marker on every recorded value and no-data markers; empty when no runs were
    /// supplied. Runs sit a fixed distance apart until they fill the width available.
    /// Two or more series are also named where their lines end.
    public var chart: String {
        guard !runs.isEmpty else { return "" }
        let metrics = Metric.all
        let plot = plot(
            width: chartWidth, height: Self.chartHeight, axis: axis(fitting: metrics))
        let axis = axisValues(in: plot).map { value in
            TemplateValue.object([
                "top": .string(Self.number(plot.y(of: value))),
                "label": .string(Self.percent(value)),
            ])
        }
        let series = metrics.compactMap { seriesContext($0, in: plot) }
        let recorded = metrics.filter { !fractions(of: [$0]).isEmpty }
        // A lone series needs no name to be told from another.
        let labels = recorded.count > 1 ? endLabels(of: recorded, in: plot) : []
        let unmeasured = unmeasuredDots(among: metrics, in: plot).map(Self.noDataDotContext)
        // Stretched only when the page is narrower than the runs need; strokes and dots
        // don't scale, so they keep their shape.
        let context: TemplateValue = [
            "axisValues": .array(axis),
            "naturalWidth": .string(Self.number(naturalWidth)),
            "positions": .string(
                runs.indices.map { Self.number(plot.x(ofRun: $0)) }.joined(separator: " ")),
            "width": .string(Self.number(plot.width)),
            "height": .string(Self.number(plot.height)),
            "series": .array(series),
            "endLabels": .array(labels.map { Self.endLabelContext($0, in: plot) }),
            "unmeasuredDots": .array(unmeasured),
            "scalesMarkup": .string(scalesMarkup(of: metrics, from: plot)),
        ]
        return TemplateRenderer.embedded.renderEmbedded("trend-chart", with: context)
    }

    /// The metric's lines and dots, grouped so the legend can hide them together; nil
    /// when it was never measured.
    private func seriesContext(_ metric: Metric, in plot: Plot) -> TemplateValue? {
        let segments = segments(of: metric, in: plot)
        guard !segments.isEmpty else { return nil }
        let noData = noDataDots(of: metric, in: plot)
        return .object([
            "name": .string(metric.name),
            "bridges": .array(
                Self.bridgePoints(segments, through: noData).map(TemplateValue.string)),
            "lines": .array(Self.linePoints(segments).map(TemplateValue.string)),
            "dots": .array(segments.joined().map { Self.dotContext($0, of: metric) }),
            "noDataDots": .array(noData.map(Self.noDataDotContext)),
        ])
    }

    /// The width at which runs sit `widestRunSpacing` apart; a lone run gets one space.
    private var naturalWidth: Double {
        Double(max(runs.count - 1, 1)) * Self.widestRunSpacing + Self.padding * 2
    }

    private var chartWidth: Double {
        min(naturalWidth, Self.widestChartWidth)
    }

    private var unavailableRuns: [(index: Int, run: RunTotals)] {
        runs.enumerated().filter { !$0.element.hasCompleteCoverage }.map { ($0.offset, $0.element) }
    }

    /// The metric's value at its last measurement before a run; nil if it had none.
    private func fraction(of metric: Metric, before index: Int) -> Double? {
        runs[..<index].reversed().lazy.compactMap { Self.recorded(metric, in: $0) }.first
            .map(Self.fraction)
    }

    private static func recorded(_ metric: Metric, in run: RunTotals) -> RunTotals.Lines? {
        guard run.hasCompleteCoverage, let count = metric.count(run), count.total > 0 else {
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

    private func plot(width: Double, height: Double, axis: ClosedRange<Double>?) -> Plot {
        Plot(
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

    /// A dashed bridge across each gap between two segments, passing through the gap's
    /// no-data dots.
    private static func bridgePoints(_ segments: [[Point]], through noData: [NoDataDot]) -> [String]
    {
        zip(segments, segments.dropFirst()).compactMap { earlier, later in
            earlier.last.flatMap { from in
                later.first.map { to in
                    let between = noData.filter { $0.x > from.x && $0.x < to.x }
                    let points = [from.coordinates] + between.map(\.coordinates) + [to.coordinates]
                    return points.joined(separator: " ")
                }
            }
        }
    }

    private static func linePoints(_ segments: [[Point]]) -> [String] {
        segments.filter { $0.count > 1 }.map { segment in
            segment.map(\.coordinates).joined(separator: " ")
        }
    }

    /// Close each measured segment independently so missing runs never acquire a fill.
    private static func areaPoints(_ segments: [[Point]], bottom: Double) -> [String] {
        segments.compactMap { segment in
            guard segment.count > 1, let first = segment.first, let last = segment.last else {
                return nil
            }
            let base = number(bottom)
            return
                (segment.map(\.coordinates)
                + ["\(number(last.x)),\(base)", "\(number(first.x)),\(base)"])
                .joined(separator: " ")
        }
    }

    /// A dot whose title names the run and the value, for pointers and screen readers.
    private static func dotContext(_ point: Point, of metric: Metric) -> TemplateValue {
        let summary = LineSummary(count: point.count.total, covered: point.count.covered)
        let value =
            "\(metric.title) \(summary.percentText) "
            + "(\(groupingDigits(summary.covered)) of \(groupingDigits(summary.count)))"
        return .object([
            "x": .string(number(point.x)),
            "y": .string(number(point.y)),
            "title": .string(title(of: point.run, showing: value)),
        ])
    }

    private static func noDataDotContext(_ noData: NoDataDot) -> TemplateValue {
        .object([
            "x": .string(number(noData.x)),
            "y": .string(number(noData.y)),
            "title": .string(title(of: noData.run, showing: "No coverage data")),
        ])
    }

    /// The run and what its dot shows, with the commit message on a line of its own.
    private static func title(of run: RunTotals, showing value: String) -> String {
        let message = run.subject.flatMap { $0.isEmpty ? nil : "\n\($0)" } ?? ""
        return "\(label(of: run)) · \(value)\(message)"
    }

    /// The top, middle and bottom of the axis; none when nothing is plotted. The axis
    /// fits the plotted values rather than starting at 0%, so readers need them.
    private func axisValues(in plot: Plot) -> [Double] {
        guard plot.plotsValues else { return [] }
        let middle = (plot.axis.lowerBound + plot.axis.upperBound) / 2
        return [plot.axis.upperBound, middle, plot.axis.lowerBound]
    }

    /// Each series' name at its last value, clear of the no-data dots that follow it, with
    /// names that would overlap moved apart.
    private func endLabels(of metrics: [Metric], in plot: Plot) -> [EndLabel] {
        let ends = metrics.compactMap { metric in
            segments(of: metric, in: plot).last?.last.map { last in
                let trailing = noDataDots(of: metric, in: plot).last?.x ?? last.x
                return (metric: metric, x: max(last.x, trailing), y: last.y)
            }
        }
        let scale = min(1.0, Self.narrowestPlotWidth / plot.width)
        let tops = SeriesEndLabels.spread(
            ends.map { SeriesEndLabels.End(x: $0.x * scale, y: $0.y) }, within: plot.height)
        return zip(ends, tops).map { EndLabel(metric: $0.metric, x: $0.x, top: $1) }
    }

    private static func endLabelContext(_ label: EndLabel, in plot: Plot) -> TemplateValue {
        .object([
            "name": .string(label.metric.name),
            "label": .string(label.metric.title),
            "left": .string(number(label.x / plot.width * 100)),
            "top": .string(number(label.top)),
        ])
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
                values: axisValues(in: refitted).map(Self.percent),
                ends: Dictionary(
                    uniqueKeysWithValues: endLabels(of: shown, in: refitted).map {
                        ($0.metric.name, Self.number($0.top))
                    }))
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
