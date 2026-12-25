import Foundation
import Testing

@testable import CovaneCore

extension Coverage {
    @Suite struct MonotoneSplineTests {
        private typealias Point = MonotoneSpline.Point

        /// Extracts cubic Bézier segments `(p0, c1, c2, p3)` from a spline path.
        private func cubicSegments(in path: String) -> [(Point, Point, Point, Point)] {
            let tokens = path.split(separator: " ")
            guard tokens.count >= 2, tokens[0] == "M" else { return [] }
            func parse(_ token: Substring) -> Point? {
                let parts = token.split(separator: ",")
                guard parts.count == 2, let x = Double(parts[0]), let y = Double(parts[1]) else {
                    return nil
                }
                return Point(x: x, y: y)
            }
            guard var current = parse(tokens[1]) else { return [] }
            var segments: [(Point, Point, Point, Point)] = []
            var index = 2
            while index + 3 < tokens.count, tokens[index] == "C" {
                if let c1 = parse(tokens[index + 1]),
                    let c2 = parse(tokens[index + 2]),
                    let end = parse(tokens[index + 3])
                {
                    segments.append((current, c1, c2, end))
                    current = end
                }
                index += 4
            }
            return segments
        }

        /// Evaluates a cubic Bézier curve's Y value at parameter `t` in `0...1`.
        private func cubicY(
            _ p0: Point, _ c1: Point, _ c2: Point, _ p3: Point, t: Double
        )
            -> Double
        {
            let u = 1 - t
            return u * u * u * p0.y
                + 3 * u * u * t * c1.y
                + 3 * u * t * t * c2.y
                + t * t * t * p3.y
        }

        @Test func fewerThanTwoPointsProduceEmptyPaths() {
            #expect(MonotoneSpline.path(through: []).isEmpty)
            #expect(MonotoneSpline.path(through: [Point(x: 4, y: 10)]).isEmpty)
            #expect(MonotoneSpline.areaPath(through: [Point(x: 4, y: 10)], bottom: 32).isEmpty)
        }

        @Test func twoPointsProduceAStraightLineWithSubPixelPrecision() {
            let path = MonotoneSpline.path(through: [Point(x: 4, y: 28), Point(x: 116, y: 4)])
            #expect(path == "M 4.00,28.00 L 116.00,4.00")
        }

        @Test func flatPlateauStaysCompletelyFlat() {
            let points = [
                Point(x: 0, y: 50), Point(x: 40, y: 50), Point(x: 80, y: 50), Point(x: 120, y: 50),
            ]
            let segments = cubicSegments(in: MonotoneSpline.path(through: points))
            #expect(segments.count == 3)
            for (p0, c1, c2, p3) in segments {
                #expect(p0.y == 50)
                #expect(c1.y == 50)
                #expect(c2.y == 50)
                #expect(p3.y == 50)
            }
        }

        @Test func stepJumpHasZeroOvershoot() {
            let points = [
                Point(x: 0, y: 100), Point(x: 40, y: 100), Point(x: 80, y: 20),
                Point(x: 120, y: 20),
            ]
            let segments = cubicSegments(in: MonotoneSpline.path(through: points))
            #expect(segments.count == 3)
            let sampleSteps = 50
            for (p0, c1, c2, p3) in segments {
                let low = min(p0.y, p3.y) - 0.01
                let high = max(p0.y, p3.y) + 0.01
                for step in 0...sampleSteps {
                    let y = cubicY(p0, c1, c2, p3, t: Double(step) / Double(sampleSteps))
                    #expect(y >= low && y <= high)
                }
            }
        }

        @Test func sharpPeakNeverOvershootsDataBounds() {
            let points = [
                Point(x: 0, y: 100), Point(x: 40, y: 10), Point(x: 80, y: 95),
                Point(x: 120, y: 100),
            ]
            let segments = cubicSegments(in: MonotoneSpline.path(through: points))
            #expect(segments.count == 3)
            let sampleSteps = 50
            for (p0, c1, c2, p3) in segments {
                let low = min(p0.y, p3.y) - 0.01
                let high = max(p0.y, p3.y) + 0.01
                for step in 0...sampleSteps {
                    let y = cubicY(p0, c1, c2, p3, t: Double(step) / Double(sampleSteps))
                    #expect(y >= low && y <= high)
                }
            }
        }

        @Test func areaPathClosesSplineDownToBaseline() {
            let points = [Point(x: 4, y: 28), Point(x: 60, y: 16), Point(x: 116, y: 4)]
            let area = MonotoneSpline.areaPath(through: points, bottom: 32)
            #expect(area.hasPrefix("M 4.00,28.00 C "))
            #expect(area.hasSuffix(" L 116.00,32.00 L 4.00,32.00 Z"))
        }
    }
}
