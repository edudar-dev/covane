/// Where the history chart writes each series' name beside the end of its line, so lines
/// can be told apart without their colours (DESIGN.md D4). Heights are the chart's pixels.
enum SeriesEndLabels {
    /// A label's line height, which the stylesheet sets to match.
    static let lineHeight = 14.0

    /// Moves labels apart until none overlap, keeping their order and each within the
    /// chart. Takes and returns their centres in the order given.
    static func spread(_ centres: [Double], within height: Double) -> [Double] {
        // Ties keep the order given, which `sorted` alone does not promise.
        let topDown = centres.indices.sorted { (centres[$0], $0) < (centres[$1], $1) }
        var placed = centres
        var lowestFree = lineHeight / 2
        for index in topDown {
            placed[index] = max(placed[index], lowestFree)
            lowestFree = placed[index] + lineHeight
        }
        var highestFree = height - lineHeight / 2
        for index in topDown.reversed() {
            placed[index] = min(placed[index], highestFree)
            highestFree = placed[index] - lineHeight
        }
        return placed
    }
}
