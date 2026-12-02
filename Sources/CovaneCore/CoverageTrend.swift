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
        let series = metrics.map { name, metric in
            var segments: [[String]] = []
            var points: [String] = []
            for (index, run) in runs.enumerated() {
                if run.unavailable == nil, let count = metric(run), count.total > 0 {
                    let percentage = Double(count.covered) / Double(count.total)
                    points.append(
                        "\(Self.number(x(index))),\(Self.number(Self.padding + (1 - percentage) * plotHeight))"
                    )
                } else if !points.isEmpty {
                    segments.append(points)
                    points = []
                }
            }
            if !points.isEmpty { segments.append(points) }
            return segments.map { segment in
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

    private static func number(_ value: Double) -> String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
    }
}
