import Foundation

/// Coverage over time, including gaps for missing metrics and runs without data.
public struct CoverageTrend: Sendable {
    private let runs: [RunTotals]
    private static let padding = 4.0
    private static let sparklineWidth = 120.0
    private static let sparklineHeight = 32.0
    private static let widestChartWidth = 1000.0
    /// The distance between runs until the chart is full: close, but with each run's column
    /// easy to point at.
    private static let widestRunSpacing = 80.0
    private static let chartHeight = 160.0
    /// Extra SVG height below the plot area reserved for the commit-rail etchings.
    private static let railBandHeight = 12.0
    /// Vertical gap below the bottom value line before the commit-rail etchings start.
    private static let railGap = 6.0
    /// The least share of coverage the vertical axis spans (5 percentage points), so
    /// sub-0.1% jitter does not dominate the curve shape.
    private static let minimumSpan = 0.05
    /// Padding around `<mask>` bounds so strokes near the chart edges are never clipped.
    private static let maskPad = 10.0
    /// Heights of resting commit-rail etchings hanging below the bottom value line.
    private static let measuredTickHeight = 6.0
    private static let gapTickHeight = 3.0

    private struct Metric: Sendable {
        let name: String
        let title: String
        let count: @Sendable (RunTotals) -> RunTotals.Lines?

        static let lines = Metric(name: "lines", title: "Lines", count: { $0.lines })
        static let regions = Metric(name: "regions", title: "Regions", count: { $0.regions })
        static let branches = Metric(name: "branches", title: "Branches", count: { $0.branches })
        static let conditions = Metric(
            name: "conditions", title: "Conditions", count: { $0.conditions })
        /// Priority order: `lines` sits on top and masks lower series at crossings.
        static let all = [lines, regions, branches, conditions]
    }

    /// One recorded value and where it is drawn.
    private struct Point {
        let runIndex: Int
        let run: RunTotals
        let count: RunTotals.Lines
        let x: Double
        let y: Double
    }

    /// A straight dashed bridge across a contiguous gap between two measured segments.
    private struct Bridge {
        let from: Point
        let to: Point
    }

    /// Precomputed per-commit Y lookup data serialized for interactive hover/selection markers.
    private struct SeriesPointData: Encodable {
        let name: String
        let ys: [Double?]
        let measured: [Bool]
    }

    /// Prepared geometry for one recorded series in the history chart.
    private struct SeriesGeometry {
        let metric: Metric
        let segments: [[Point]]
        let linePaths: [String]
        let bridges: [Bridge]
        let islands: [Point]
        let anchor: Point?
        let pointData: SeriesPointData
    }

    /// Where runs and fractions covered fall inside an SVG of a given size.
    private struct Plot {
        let width: Double
        let height: Double
        let runCount: Int
        var axis: ClosedRange<Double>
        /// False when no run has a value, so the axis is only a placeholder.
        let plotsValues: Bool

        var railTop: Double { height - CoverageTrend.padding + CoverageTrend.railGap }
        var svgHeight: Double { height + CoverageTrend.railBandHeight }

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

    /// A compact line-only chart; empty without at least two consecutive measured runs.
    public var sparkline: String {
        sparkline(of: .lines)
    }

    /// A compact region-only chart; empty without at least two consecutive runs recording
    /// regions.
    public var regionSparkline: String {
        sparkline(of: .regions)
    }

    private func sparkline(of metric: Metric) -> String {
        // Runs without data only break the line, so they don't widen the axis: a sparkline
        // is too small for the chart's marks.
        let plot = plot(
            width: Self.sparklineWidth, height: Self.sparklineHeight,
            axis: Self.axis(spanning: fractions(of: [metric])))
        let segments = segments(of: metric, in: plot)
        let lines = Self.splinePaths(segments)
        guard !lines.isEmpty else { return "" }
        let context: TemplateValue = [
            "width": .string(Self.number(plot.width)),
            "height": .string(Self.number(plot.height)),
            "metric": .string(metric.name),
            "lines": .array(lines.map(TemplateValue.string)),
            "areas": .array(
                Self.splineAreaPaths(segments, bottom: plot.height).map(TemplateValue.string)),
        ]
        return TemplateRenderer.embedded.renderEmbedded("sparkline", with: context)
    }

    /// Lines and any recorded region, branch and condition series, rendered as monotone
    /// cubic splines with dashed gap bridges, crossing masks, and a bottom commit rail.
    /// Empty when no runs were supplied.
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
        // Build in priority order (lines first), then reverse for bottom-to-top SVG painting.
        let prioritized = metrics.compactMap { seriesGeometry($0, in: plot) }
        let masks = Self.masksContext(for: prioritized, in: plot)
        let maskedNames = Set(masks.map(\.name))
        let painted = prioritized.reversed().map {
            Self.seriesTemplateValue($0, hasMask: maskedNames.contains($0.metric.name))
        }
        let context: TemplateValue = [
            "axisValues": .array(axis),
            "naturalWidth": .string(Self.number(naturalWidth)),
            "positions": .string(
                runs.indices.map { MonotoneSpline.coordinate(plot.x(ofRun: $0)) }
                    .joined(separator: " ")),
            "width": .string(Self.number(plot.width)),
            "height": .string(Self.number(plot.svgHeight)),
            "railTop": .string(MonotoneSpline.coordinate(plot.railTop)),
            "masks": .array(masks.map(\.templateValue)),
            "railTicks": .array(railTicks(in: plot)),
            "series": .array(painted),
            "pointsMarkup": .string(Self.pointsMarkup(for: prioritized.map(\.pointData))),
            "scalesMarkup": .string(scalesMarkup(of: metrics, from: plot)),
        ]
        return TemplateRenderer.embedded.renderEmbedded("trend-chart", with: context)
    }

    private func seriesGeometry(_ metric: Metric, in plot: Plot) -> SeriesGeometry? {
        let segments = segments(of: metric, in: plot)
        guard !segments.isEmpty else { return nil }
        let bridges = Self.bridges(between: segments)
        let anchor = segments.last?.last
        let islands = segments.compactMap { segment -> Point? in
            guard segment.count == 1, let only = segment.first else { return nil }
            // Avoid duplicating the rightmost endpoint anchor when it is also an island.
            return only.runIndex == anchor?.runIndex ? nil : only
        }
        let pointData = buildPointData(
            for: metric, segments: segments, bridges: bridges, in: plot)
        return SeriesGeometry(
            metric: metric,
            segments: segments,
            linePaths: Self.splinePaths(segments),
            bridges: bridges,
            islands: islands,
            anchor: anchor,
            pointData: pointData)
    }

    private func buildPointData(
        for metric: Metric, segments: [[Point]], bridges: [Bridge], in plot: Plot
    ) -> SeriesPointData {
        var ys = [Double?](repeating: nil, count: runs.count)
        var measured = [Bool](repeating: false, count: runs.count)
        for point in segments.joined() {
            ys[point.runIndex] = Self.roundTwo(point.y)
            measured[point.runIndex] = true
        }
        for bridge in bridges {
            let xSpan = bridge.to.x - bridge.from.x
            guard xSpan > 0 else { continue }
            for index in (bridge.from.runIndex + 1)..<bridge.to.runIndex {
                let ratio = (plot.x(ofRun: index) - bridge.from.x) / xSpan
                let interpolatedY = bridge.from.y + ratio * (bridge.to.y - bridge.from.y)
                ys[index] = Self.roundTwo(interpolatedY)
            }
        }
        return SeriesPointData(name: metric.name, ys: ys, measured: measured)
    }

    private struct MaskContext {
        let name: String
        let templateValue: TemplateValue
    }

    /// Builds `<mask>` definitions so each lower series is knocked out cleanly where any
    /// higher-priority series' solid path crosses it.
    private static func masksContext(
        for prioritized: [SeriesGeometry], in plot: Plot
    )
        -> [MaskContext]
    {
        let maskOrigin = MonotoneSpline.coordinate(-maskPad)
        let maskWidth = MonotoneSpline.coordinate(plot.width + maskPad * 2)
        let maskHeight = MonotoneSpline.coordinate(plot.height + maskPad * 2)
        var masks: [MaskContext] = []
        for index in prioritized.indices {
            let lower = prioritized[index]
            guard !lower.linePaths.isEmpty else { continue }
            let upperCutouts = prioritized[..<index].compactMap { upper -> TemplateValue? in
                guard !upper.linePaths.isEmpty else { return nil }
                return .object([
                    "name": .string(upper.metric.name),
                    "paths": .array(upper.linePaths.map(TemplateValue.string)),
                ])
            }
            guard !upperCutouts.isEmpty else { continue }
            masks.append(
                MaskContext(
                    name: lower.metric.name,
                    templateValue: .object([
                        "name": .string(lower.metric.name),
                        "x": .string(maskOrigin),
                        "y": .string(maskOrigin),
                        "width": .string(maskWidth),
                        "height": .string(maskHeight),
                        "cutouts": .array(upperCutouts),
                    ])))
        }
        return masks
    }

    private static func seriesTemplateValue(
        _ geometry: SeriesGeometry, hasMask: Bool
    )
        -> TemplateValue
    {
        let bridges = geometry.bridges.map { bridge in
            TemplateValue.object([
                "x1": .string(MonotoneSpline.coordinate(bridge.from.x)),
                "y1": .string(MonotoneSpline.coordinate(bridge.from.y)),
                "x2": .string(MonotoneSpline.coordinate(bridge.to.x)),
                "y2": .string(MonotoneSpline.coordinate(bridge.to.y)),
            ])
        }
        let islands = geometry.islands.map { dotContext($0, of: geometry.metric) }
        let anchors = geometry.anchor.map { [dotContext($0, of: geometry.metric)] } ?? []
        return .object([
            "name": .string(geometry.metric.name),
            "maskId": .string(hasMask ? "trend-mask-\(geometry.metric.name)" : ""),
            "bridges": .array(bridges),
            "lines": .array(geometry.linePaths.map(TemplateValue.string)),
            "islands": .array(islands),
            "anchors": .array(anchors),
        ])
    }

    /// Subtle rug etchings beneath the bottom value line marking every commit, visually
    /// distinguishing measured commits from coverage gaps.
    private func railTicks(in plot: Plot) -> [TemplateValue] {
        let y1 = MonotoneSpline.coordinate(plot.railTop)
        let measuredY2 = MonotoneSpline.coordinate(plot.railTop + Self.measuredTickHeight)
        let gapY2 = MonotoneSpline.coordinate(plot.railTop + Self.gapTickHeight)
        return runs.enumerated().map { index, run in
            let isGap = !run.hasCompleteCoverage
            return .object([
                "x": .string(MonotoneSpline.coordinate(plot.x(ofRun: index))),
                "y1": .string(y1),
                "y2": .string(isGap ? gapY2 : measuredY2),
                "isGap": .bool(isGap),
            ])
        }
    }

    private static func pointsMarkup(for series: [SeriesPointData]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let json = try? encoder.encode(series) else { return "" }
        return
            #"<script type="application/json" class="trend-points">\#(String(decoding: json, as: UTF8.self))</script>"#
    }

    /// The width at which runs sit `widestRunSpacing` apart; a lone run gets one space.
    private var naturalWidth: Double {
        Double(max(runs.count - 1, 1)) * Self.widestRunSpacing + Self.padding * 2
    }

    private var chartWidth: Double {
        min(naturalWidth, Self.widestChartWidth)
    }

    private static func recorded(_ metric: Metric, in run: RunTotals) -> RunTotals.Lines? {
        guard run.hasCompleteCoverage, let count = metric.count(run), count.total > 0 else {
            return nil
        }
        return count
    }

    /// Fractions covered that the metrics plot, widened to the minimum span and kept
    /// inside 0...1; nil when they plot nothing.
    private func axis(fitting metrics: [Metric]) -> ClosedRange<Double>? {
        Self.axis(spanning: fractions(of: metrics))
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
                        runIndex: index, run: run, count: count, x: plot.x(ofRun: index),
                        y: plot.y(of: Self.fraction(count))))
            } else if !points.isEmpty {
                segments.append(points)
                points = []
            }
        }
        if !points.isEmpty { segments.append(points) }
        return segments
    }

    /// A single straight dashed bridge across each contiguous gap between two segments.
    private static func bridges(between segments: [[Point]]) -> [Bridge] {
        zip(segments, segments.dropFirst()).compactMap { earlier, later in
            guard let from = earlier.last, let to = later.first else { return nil }
            return Bridge(from: from, to: to)
        }
    }

    private static func splinePaths(_ segments: [[Point]]) -> [String] {
        segments.compactMap { segment in
            let path = MonotoneSpline.path(through: segment.map { .init(x: $0.x, y: $0.y) })
            return path.isEmpty ? nil : path
        }
    }

    /// Close each measured segment independently so missing runs never acquire a fill.
    private static func splineAreaPaths(_ segments: [[Point]], bottom: Double) -> [String] {
        segments.compactMap { segment in
            let path = MonotoneSpline.areaPath(
                through: segment.map { .init(x: $0.x, y: $0.y) }, bottom: bottom)
            return path.isEmpty ? nil : path
        }
    }

    /// A dot whose title names the run and the value, for pointers and screen readers.
    private static func dotContext(_ point: Point, of metric: Metric) -> TemplateValue {
        let summary = LineSummary(count: point.count.total, covered: point.count.covered)
        let value =
            "\(metric.title) \(summary.percentText) "
            + "(\(groupingDigits(summary.covered)) of \(groupingDigits(summary.count)))"
        return .object([
            "x": .string(MonotoneSpline.coordinate(point.x)),
            "y": .string(MonotoneSpline.coordinate(point.y)),
            "title": .string(title(of: point.run, showing: value)),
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

    /// Every choice of the recorded series, keyed by their names in order, for the
    /// legend's script; empty with fewer than two, when there is nothing to refit.
    private func scalesMarkup(of metrics: [Metric], from drawn: Plot) -> String {
        let recorded = metrics.filter { !fractions(of: [$0]).isEmpty }
        guard recorded.count > 1 else { return "" }
        let choices = recorded.reduce([[Metric]]([[]])) { choices, metric in
            choices + choices.map { $0 + [metric] }
        }
        let scales = choices.compactMap { shown -> (String, SeriesRescaling.Scale)? in
            guard !shown.isEmpty,
                let axis = Self.axis(spanning: fractions(of: shown))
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

    private static func roundTwo(_ value: Double) -> Double {
        (value * 100).rounded() / 100
    }
}
