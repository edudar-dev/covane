import Foundation

/// The percentage boundaries for the coverage colour bands.
public struct CoverageThresholds: Sendable, Decodable {
    public static let defaults = CoverageThresholds()
    public let high: Int
    public let medium: Int

    private init() {
        high = 90
        medium = 75
    }

    /// Creates thresholds with 0 <= medium < high <= 100.
    public init(high: Int, medium: Int) throws {
        guard 0 <= medium, medium < high, high <= 100 else {
            throw InvalidThresholds()
        }
        self.high = high
        self.medium = medium
    }

    private enum CodingKeys: String, CodingKey { case high, medium }

    public init(from decoder: any Decoder) throws {
        do {
            let fields = try decoder.container(keyedBy: CodingKeys.self)
            let high =
                try fields.decodeIfPresent(Double.self, forKey: .high) ?? Double(Self.defaults.high)
            let medium =
                try fields.decodeIfPresent(Double.self, forKey: .medium)
                ?? Double(Self.defaults.medium)
            guard let high = Int(exactly: high), let medium = Int(exactly: medium) else {
                throw InvalidThresholds()
            }
            try self.init(high: high, medium: medium)
        } catch is DecodingError {
            throw InvalidThresholds()
        }
    }

    struct InvalidThresholds: LocalizedError {
        var errorDescription: String? {
            "Coverage thresholds must be whole percentages with 0 <= medium < high <= 100."
        }
    }
}

/// The colour band a coverage percentage falls in (docs/DECISIONS.md, D4).
public enum CoverageTier: String, Sendable {
    case high
    case medium
    case low

    /// The tier of `covered` out of `total`; a file with no code counts as high,
    /// since nothing in it went untested.
    public init(covered: Int, total: Int, thresholds: CoverageThresholds = .defaults) {
        // Whole numbers, so a file exactly on a boundary never lands below it.
        if covered * 100 >= total * thresholds.high {
            self = .high
        } else if covered * 100 >= total * thresholds.medium {
            self = .medium
        } else {
            self = .low
        }
    }

    /// The tier of a percentage computed in floating point, such as a mean of shares.
    init(percent: Double, thresholds: CoverageThresholds = .defaults) {
        if percent >= Double(thresholds.high) - Self.roundingError {
            self = .high
        } else if percent >= Double(thresholds.medium) - Self.roundingError {
            self = .medium
        } else {
            self = .low
        }
    }

    /// Far above what averaging shares can lose, far below any real shortfall.
    private static let roundingError = 1e-9
}
