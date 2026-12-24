/// Where the history chart writes each series' name beside the end of its line, so lines
/// can be told apart without their colours (DESIGN.md D4). Measures are in pixels.
enum SeriesEndLabels {
    /// A label's line height, which the stylesheet sets to match.
    static let lineHeight = 14.0
    /// The horizontal room reserved for a label, which the stylesheet sets to match.
    static let labelRoom = 80.0

    /// Where a line ends, in horizontal pixels at the plot's narrowest width and vertical
    /// pixels within the chart.
    struct End {
        let x: Double
        let y: Double
    }

    /// Moves labels apart until no horizontally overlapping pair collides vertically,
    /// keeping their vertical order and each within the chart. Returns their vertical
    /// centres in the order given.
    static func spread(_ ends: [End], within height: Double) -> [Double] {
        // Ties keep the order given, which `sorted` alone does not promise.
        let topDown = ends.indices.sorted { (ends[$0].y, $0) < (ends[$1].y, $1) }
        var placed = ends.map(\.y)
        for position in topDown.indices {
            let index = topDown[position]
            var lowestFree = lineHeight / 2
            for earlier in topDown[..<position]
            where overlapHorizontally(ends[earlier], ends[index]) {
                lowestFree = max(lowestFree, placed[earlier] + lineHeight)
            }
            placed[index] = max(placed[index], lowestFree)
        }
        for position in topDown.indices.reversed() {
            let index = topDown[position]
            var highestFree = height - lineHeight / 2
            for later in topDown[(position + 1)...]
            where overlapHorizontally(ends[later], ends[index]) {
                highestFree = min(highestFree, placed[later] - lineHeight)
            }
            placed[index] = min(placed[index], highestFree)
        }
        return placed
    }

    private static func overlapHorizontally(_ first: End, _ second: End) -> Bool {
        abs(first.x - second.x) < labelRoom
    }
}
