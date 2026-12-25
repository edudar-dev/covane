import Foundation

/// Generates SVG cubic Bézier paths using Fritsch–Carlson monotone cubic interpolation
/// so flat runs stay flat and transitions never overshoot their data values.
enum MonotoneSpline {
    /// A 2D point in SVG coordinates.
    struct Point: Equatable, Sendable {
        let x: Double
        let y: Double
    }

    /// Below this secant slope magnitude, a segment is treated as flat so rounding noise
    /// never introduces artificial curvature.
    private static let flatSlopeTolerance = 1e-12
    /// Fritsch–Carlson monotonicity circle radius (`alpha^2 + beta^2 <= 3^2`).
    private static let monotonicityRadius = 3.0
    private static let monotonicityRadiusSquared = monotonicityRadius * monotonicityRadius

    /// Formats an SVG coordinate with two fractional digits for smooth antialiasing.
    static func coordinate(_ value: Double) -> String {
        String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    /// Returns an SVG path `d` attribute joining `points` (ordered by strictly increasing `x`),
    /// or an empty string when fewer than two points are provided.
    static func path(through points: [Point]) -> String {
        guard points.count >= 2 else { return "" }
        let start = "M \(pair(points[0]))"
        if points.count == 2 {
            return "\(start) L \(pair(points[1]))"
        }
        let slopes = tangents(for: points)
        var commands = [start]
        commands.reserveCapacity(points.count)
        for index in 0..<(points.count - 1) {
            let p0 = points[index]
            let p1 = points[index + 1]
            let span = p1.x - p0.x
            let controlOffset = span / 3.0
            let c1 = Point(x: p0.x + controlOffset, y: p0.y + slopes[index] * controlOffset)
            let c2 = Point(x: p1.x - controlOffset, y: p1.y - slopes[index + 1] * controlOffset)
            commands.append("C \(pair(c1)) \(pair(c2)) \(pair(p1))")
        }
        return commands.joined(separator: " ")
    }

    /// Returns a closed SVG area path `d` attribute tracing `points` and closing down to
    /// `bottom`, or an empty string when fewer than two points are provided.
    static func areaPath(through points: [Point], bottom: Double) -> String {
        let curve = path(through: points)
        guard !curve.isEmpty, let first = points.first, let last = points.last else { return "" }
        let base = coordinate(bottom)
        return "\(curve) L \(coordinate(last.x)),\(base) L \(coordinate(first.x)),\(base) Z"
    }

    /// Computes Fritsch–Carlson monotone tangents at every point.
    private static func tangents(for points: [Point]) -> [Double] {
        let segmentCount = points.count - 1
        var secants = [Double](repeating: 0, count: segmentCount)
        for index in 0..<segmentCount {
            let dx = points[index + 1].x - points[index].x
            secants[index] = dx > 0 ? (points[index + 1].y - points[index].y) / dx : 0
        }

        var slopes = [Double](repeating: 0, count: points.count)
        slopes[0] = secants[0]
        slopes[segmentCount] = secants[segmentCount - 1]
        for index in 1..<segmentCount {
            let left = secants[index - 1]
            let right = secants[index]
            if left * right > 0 {
                slopes[index] = (left + right) / 2.0
            }
        }

        for index in 0..<segmentCount {
            let delta = secants[index]
            if abs(delta) < flatSlopeTolerance {
                slopes[index] = 0
                slopes[index + 1] = 0
                continue
            }
            var alpha = slopes[index] / delta
            var beta = slopes[index + 1] / delta
            if alpha < 0 {
                slopes[index] = 0
                alpha = 0
            }
            if beta < 0 {
                slopes[index + 1] = 0
                beta = 0
            }
            let normSquared = alpha * alpha + beta * beta
            if normSquared > monotonicityRadiusSquared {
                let scale = monotonicityRadius / sqrt(normSquared)
                slopes[index] = scale * alpha * delta
                slopes[index + 1] = scale * beta * delta
            }
        }
        return slopes
    }

    private static func pair(_ point: Point) -> String {
        "\(coordinate(point.x)),\(coordinate(point.y))"
    }
}
