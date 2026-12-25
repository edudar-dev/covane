import Foundation

/// Metadata for the newest published run, written beside the History page as `latest.json`
/// so older Coverage and Tests pages can show a notice when they are not the latest commit
/// (DECISIONS.md D7, D9).
public struct LatestRun: Sendable, Equatable, Codable {
    public static let fileName = "latest.json"

    public let folder: String
    /// Short commit hash of the newest published run, when recorded.
    public let commit: String?
    /// Reason the newest run has no coverage; nil when it has coverage.
    public let unavailable: String?

    public init(folder: String, commit: String? = nil, unavailable: String? = nil) {
        self.folder = folder
        self.commit = commit
        self.unavailable = unavailable
    }

    /// Pretty-printed JSON with sorted keys for deterministic output.
    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    public init(json: Data) throws {
        self = try JSONDecoder().decode(Self.self, from: json)
    }
}
