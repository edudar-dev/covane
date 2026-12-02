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

    /// Accepts runs in any order; points are ordered by date, then commit.
    public init(runs: [RunTotals]) {
        self.runs = runs.sorted { ($0.date, $0.commit ?? "") < ($1.date, $1.commit ?? "") }
    }

    /// A compact line-only chart; empty when no runs were supplied.
    public var sparkline: String {
        svg(
            width: Self.sparklineWidth, height: Self.sparklineHeight,
            metrics: [("lines", { $0.lines })])
    }

    /// Lines and any recorded branch/condition series, with no-data markers.
    public var chart: String {
        svg(
            width: Self.chartWidth, height: Self.chartHeight,
            metrics: [
                ("lines", { $0.lines }), ("branches", { $0.branches }),
                ("conditions", { $0.conditions }),
            ])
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
                fractions.append(Double(count.covered) / Double(count.total))
            }
        }
        guard let low = fractions.min(), let high = fractions.max() else { return nil }
        let extra = max(0, Self.minimumSpan - (high - low)) / 2
        let upper = min(1, high + extra)
        let lower = max(0, min(low - extra, upper - Self.minimumSpan))
        return lower...upper
    }

    private func svg(
        width: Double, height: Double, metrics: [(String, (RunTotals) -> RunTotals.Lines?)]
    ) -> String {
        guard !runs.isEmpty else { return "" }
        let plotWidth = width - Self.padding * 2
        let plotHeight = height - Self.padding * 2
        let x = { (index: Int) in
            Self.padding
                + (self.runs.count == 1
                    ? plotWidth / 2 : Double(index) / Double(self.runs.count - 1) * plotWidth)
        }
        let axis = self.axis ?? 0...1
        let series = metrics.map { name, metric in
            var segments: [[String]] = []
            var points: [String] = []
            for (index, run) in runs.enumerated() {
                if run.unavailable == nil, let count = metric(run), count.total > 0 {
                    let percentage = Double(count.covered) / Double(count.total)
                    points.append(
                        "\(Self.number(x(index))),\(Self.number(Self.padding + (axis.upperBound - percentage) / (axis.upperBound - axis.lowerBound) * plotHeight))"
                    )
                } else if !points.isEmpty {
                    segments.append(points)
                    points = []
                }
            }
            if !points.isEmpty { segments.append(points) }
            let bridges = zip(segments, segments.dropFirst()).compactMap { earlier, later in
                earlier.last.flatMap { from in
                    later.first.map { to in
                        #"<polyline class="trend-\#(name) trend-gap" points="\#(from) \#(to)"/>"#
                    }
                }
            }
            return bridges.joined()
                + segments.map { segment in
                    if segment.count == 1, let point = segment.first {
                        let coordinates = point.split(separator: ",")
                        return
                            #"<circle class="trend-\#(name)" cx="\#(coordinates[0])" cy="\#(coordinates[1])" r="\#(Self.pointRadius)"/>"#
                    }
                    return
                        #"<polyline class="trend-\#(name)" points="\#(segment.joined(separator: " "))"/>"#
                }.joined()
        }.joined()
        let missing = runs.enumerated().filter { $0.element.unavailable != nil }.map { index, _ in
            #"<circle class="trend-unavailable" cx="\#(Self.number(x(index)))" cy="\#(Self.number(height - Self.padding))" r="\#(Self.unavailableRadius)"><title>No coverage data</title></circle>"#
        }.joined()
        return
            #"<svg class="coverage-trend" viewBox="0 0 \#(Self.number(width)) \#(Self.number(height))" role="img" aria-label="Coverage history"><title>Coverage history</title>\#(series)\#(missing)</svg>"#
    }

    private static func percent(_ fraction: Double) -> String {
        String(format: "%.1f%%", locale: Locale(identifier: "en_US_POSIX"), fraction * 100)
    }

    private static func number(_ value: Double) -> String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
