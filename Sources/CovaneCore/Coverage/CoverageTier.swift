/// The colour band a coverage percentage falls in (docs/DESIGN.md, D4).
public enum CoverageTier: String, Sendable {
    /// 90% and up.
    case high
    /// 75% and up.
    case medium
    case low

    /// The tier of `covered` out of `total`; a file with no code counts as high,
    /// since nothing in it went untested.
    public init(covered: Int, total: Int) {
        // Whole numbers, so a file exactly on a boundary never lands below it.
        if covered * 100 >= total * Self.highPercent {
            self = .high
        } else if covered * 100 >= total * Self.mediumPercent {
            self = .medium
        } else {
            self = .low
        }
    }

    /// The tier of a percentage computed in floating point, such as a mean of shares.
    init(percent: Double) {
        if percent >= Double(Self.highPercent) - Self.roundingError {
            self = .high
        } else if percent >= Double(Self.mediumPercent) - Self.roundingError {
            self = .medium
        } else {
            self = .low
        }
    }

    private static let highPercent = 90
    private static let mediumPercent = 75
    /// Far above what averaging shares can lose, far below any real shortfall.
    private static let roundingError = 1e-9
}
