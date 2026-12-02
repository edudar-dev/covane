import Foundation

/// Coverage over time, including gaps for missing metrics and runs without data.
public struct CoverageTrend: Sendable {
    private let runs: [RunTotals]
    private static let padding = 4.0
    private static let sparklineWidth = 120.0
    private static let sparklineHeight = 32.0
    private static let chartWidth = 640.0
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
        let height: Double
        let runCount: Int
        let axis: ClosedRange<Double>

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
        let plot = plot(width: Self.sparklineWidth, height: Self.sparklineHeight)
        let segments = segments(of: .lines, in: plot)
        let loneDots = segments.filter { $0.count == 1 }.joined().map {
            Self.dotStart($0, of: .lines) + "/>"
        }
        return svg(
            plot, role: "img", contents: Self.polylines(segments, of: .lines) + loneDots.joined())
    }

    /// Lines and any recorded branch/condition series, with a marker on every recorded
    /// value and no-data markers; empty when no runs were supplied.
    public var chart: String {
        guard !runs.isEmpty else { return "" }
        let plot = plot(width: Self.chartWidth, height: Self.chartHeight)
        let series = [Metric.lines, .branches, .conditions].map { metric in
            let segments = segments(of: metric, in: plot)
            let markers = segments.joined().map { Self.marker($0, of: metric) }
            return Self.polylines(segments, of: metric) + markers.joined()
        }
        return svg(plot, role: "group", contents: series.joined())
    }

    /// The vertical axis as text, for example `89.8%–99.9%`; nil when nothing is plotted.
    /// The axis fits the plotted values rather than starting at 0%, so readers need it.
    public var scaleText: String? {
        guard let axis else { return nil }
        return "\(Self.percent(axis.lowerBound))–\(Self.percent(axis.upperBound))"
    }

    /// Fractions covered that every series plots, widened to the minimum span and kept
    /// inside 0...1.
    private var axis: ClosedRange<Double>? {
        var fractions: [Double] = []
        for run in runs where run.unavailable == nil {
            for count in [run.lines, run.branches, run.conditions] {
                guard let count, count.total > 0 else { continue }
                fractions.append(Self.fraction(count))
            }
        }
        guard let low = fractions.min(), let high = fractions.max() else { return nil }
        let extra = max(0, Self.minimumSpan - (high - low)) / 2
        let upper = min(1, high + extra)
        let lower = max(0, min(low - extra, upper - Self.minimumSpan))
        return lower...upper
    }

    private func plot(width: Double, height: Double) -> Plot {
        Plot(width: width, height: height, runCount: runs.count, axis: axis ?? 0...1)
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

    private static func dotStart(_ point: Point, of metric: Metric) -> String {
        #"<circle class="trend-\#(metric.name)" cx="\#(number(point.x))" cy="\#(number(point.y))" r="\#(pointRadius)""#
    }

    /// A dot whose title names the run and the value, for pointers and screen readers.
    private static func marker(_ point: Point, of metric: Metric) -> String {
        let summary = LineSummary(count: point.count.total, covered: point.count.covered)
        let value =
            "\(metric.title) \(summary.percentText) "
            + "(\(groupingDigits(summary.covered)) of \(groupingDigits(summary.count)))"
        return dotStart(point, of: metric)
            + "><title>\(escapingHTML(label(of: point.run))) · \(value)</title></circle>"
    }

    private func svg(_ plot: Plot, role: String, contents: String) -> String {
        let missing = runs.enumerated().filter { $0.element.unavailable != nil }.map { index, run in
            #"<circle class="trend-unavailable" cx="\#(Self.number(plot.x(ofRun: index)))" cy="\#(Self.number(plot.height - Self.padding))" r="\#(Self.unavailableRadius)"><title>\#(escapingHTML(Self.label(of: run))) · No coverage data</title></circle>"#
        }
        return
            #"<svg class="coverage-trend" viewBox="0 0 \#(Self.number(plot.width)) \#(Self.number(plot.height))" role="\#(role)" aria-label="Coverage history"><title>Coverage history</title>\#(contents)\#(missing.joined())</svg>"#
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
