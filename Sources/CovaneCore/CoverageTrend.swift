import Foundation

/// Coverage over time, including gaps for missing metrics and runs without data.
public struct CoverageTrend: Sendable {
    private let runs: [RunTotals]
    private static let padding = 4.0
    private static let sparklineWidth = 120.0
    private static let sparklineHeight = 32.0
    private static let widestChartWidth = 1000.0
    /// The distance between runs until the chart is full: room for a commit label beside
    /// a neighbouring one, even next to the outermost label, which turns inward.
    private static let widestRunSpacing = 80.0
    private static let chartHeight = 160.0
    /// The strip under the chart's scale that holds the no-data markers, so none reads
    /// as a value.
    private static let noDataStripHeight = 16.0
    private static let pointRadius = 2
    private static let unavailableRadius = 3
    /// The least share of coverage the vertical axis spans, so a 0.1-point change isn't
    /// drawn as a cliff.
    private static let minimumSpan = 0.035
    /// As many commit labels as fit side by side under a full-width chart, and on a
    /// phone.
    private static let maximumCommitLabels = 8
    private static let maximumNarrowCommitLabels = 4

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

    /// Where runs and fractions covered fall inside an SVG of a given size.
    private struct Plot {
        let width: Double
        /// The height the axis spans, with its padding.
        let height: Double
        /// Extra room under the axis.
        var stripHeight = 0.0
        let runCount: Int
        let axis: ClosedRange<Double>
        /// False when no run has a value, so the axis is only a placeholder.
        let plotsValues: Bool

        var drawingHeight: Double { height + stripHeight }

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
        let plot = plot(
            width: Self.sparklineWidth, height: Self.sparklineHeight, fitting: [.lines])
        let segments = segments(of: .lines, in: plot)
        let loneDots = segments.filter { $0.count == 1 }.joined().map { point in
            #"<circle class="trend-lines" cx="\#(Self.number(point.x))" cy="\#(Self.number(point.y))" r="\#(Self.pointRadius)"/>"#
        }
        let missing = unavailableRuns.map { index, run in
            #"<circle class="trend-unavailable" cx="\#(Self.number(plot.x(ofRun: index)))" cy="\#(Self.number(plot.height - Self.padding))" r="\#(Self.unavailableRadius)"><title>\#(escapingHTML(Self.label(of: run))) · No coverage data</title></circle>"#
        }
        return svg(
            plot, attributes: #"role="img""#,
            contents: Self.polylines(segments, of: .lines) + loneDots.joined() + missing.joined())
    }

    /// Lines and any recorded region, branch and condition series, with percentage and commit axes,
    /// a marker on every recorded value and no-data markers; empty when no runs were
    /// supplied. Runs sit a fixed distance apart until they fill the width available.
    public var chart: String {
        guard !runs.isEmpty else { return "" }
        let metrics = [Metric.lines, .regions, .branches, .conditions]
        var plot = plot(width: chartWidth, height: Self.chartHeight, fitting: metrics)
        plot.stripHeight = Self.noDataStripHeight
        let series = metrics.map { metric in
            let segments = segments(of: metric, in: plot)
            let markers = segments.joined().map { Self.marker($0, of: metric) }
            return Self.polylines(segments, of: metric) + markers.joined()
        }
        let missing = unavailableRuns.map { index, run in
            Self.dot(
                x: plot.x(ofRun: index), y: plot.height + plot.stripHeight / 2,
                style: "trend-unavailable",
                title: "\(Self.label(of: run)) · No coverage data")
        }
        let values = axisValues(in: plot)
        // Stretched only when the page is narrower than the runs need; strokes and dots
        // don't scale, so they keep their shape.
        let drawing = svg(
            plot, attributes: #"preserveAspectRatio="none" role="group""#,
            contents: series.joined() + missing.joined())
        return #"<div class="trend-plot">"#
            + #"<div class="trend-values">\#(Self.valueLabels(values, in: plot))</div>"#
            + #"<div class="trend-area">\#(Self.gridLines(values, in: plot))"#
            + #"<div class="trend-data" style="width: min(100%, \#(Self.number(naturalWidth))px)">"#
            + drawing
            + #"<div class="trend-commits">\#(commitLabels(in: plot))</div></div></div></div>"#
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

    /// Fractions covered that the metrics plot, widened to the minimum span and kept
    /// inside 0...1; nil when they plot nothing.
    private func axis(fitting metrics: [Metric]) -> ClosedRange<Double>? {
        var fractions: [Double] = []
        for run in runs where run.unavailable == nil {
            for metric in metrics {
                guard let count = metric.count(run), count.total > 0 else { continue }
                fractions.append(Self.fraction(count))
            }
        }
        guard let low = fractions.min(), let high = fractions.max() else { return nil }
        let extra = max(0, Self.minimumSpan - (high - low)) / 2
        let upper = min(1, high + extra)
        let lower = max(0, min(low - extra, upper - Self.minimumSpan))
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
            if run.unavailable == nil, let count = metric.count(run), count.total > 0 {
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

    /// A line through each segment, and a dashed bridge across each gap between two.
    private static func polylines(_ segments: [[Point]], of metric: Metric) -> String {
        let bridges = zip(segments, segments.dropFirst()).compactMap { earlier, later in
            earlier.last.flatMap { from in
                later.first.map { to in
                    #"<polyline class="trend-\#(metric.name) trend-gap" points="\#(from.coordinates) \#(to.coordinates)"/>"#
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
            title: "\(label(of: point.run)) · \(value)")
    }

    /// A zero-length path with round caps: unlike a circle, it stays round when the
    /// chart is stretched.
    private static func dot(x: Double, y: Double, style: String, title: String) -> String {
        #"<path class="\#(style) trend-dot" d="M\#(number(x)),\#(number(y))h0">"#
            + "<title>\(escapingHTML(title))</title></path>"
    }

    private func svg(_ plot: Plot, attributes: String, contents: String) -> String {
        #"<svg class="coverage-trend" viewBox="0 0 \#(Self.number(plot.width)) \#(Self.number(plot.drawingHeight))" \#(attributes) aria-label="Coverage history"><title>Coverage history</title>\#(contents)</svg>"#
    }

    /// The top, middle and bottom of the axis; none when nothing is plotted. The axis
    /// fits the plotted values rather than starting at 0%, so readers need them.
    private func axisValues(in plot: Plot) -> [Double] {
        guard plot.plotsValues else { return [] }
        let middle = (plot.axis.lowerBound + plot.axis.upperBound) / 2
        return [plot.axis.upperBound, middle, plot.axis.lowerBound]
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

    /// Up to `picks` of the indices below `count`, evenly spaced and always including
    /// the first and the last.
    private static func evenlySpaced(_ picks: Int, below count: Int) -> [Int] {
        let picks = min(picks, count)
        guard picks > 1 else { return Array(0..<picks) }
        return (0..<picks).map { pick in
            Int((Double(pick * (count - 1)) / Double(picks - 1)).rounded())
        }
    }

    /// Commits under evenly spaced runs, each showing its message on hover.
    private func commitLabels(in plot: Plot) -> String {
        let labelled = Self.evenlySpaced(Self.maximumCommitLabels, below: runs.count)
        let kept = Self.evenlySpaced(Self.maximumNarrowCommitLabels, below: labelled.count)
        return labelled.enumerated().map { position, index in
            // The outermost labels turn inward so they stay inside the chart.
            let edge =
                runs.count == 1
                ? "" : index == 0 ? " first" : index == runs.count - 1 ? " last" : ""
            let minor = kept.contains(position) ? "" : " minor"
            let left = Self.number(plot.x(ofRun: index) / plot.width * 100)
            let message = runs[index].subject.flatMap { $0.isEmpty ? nil : $0 }
            let tooltip = message.map { #" title="\#(escapingHTML($0))""# } ?? ""
            return
                #"<span class="trend-commit\#(edge)\#(minor)" style="left: \#(left)%"\#(tooltip)>"#
                + "\(escapingHTML(Self.label(of: runs[index])))</span>"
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
