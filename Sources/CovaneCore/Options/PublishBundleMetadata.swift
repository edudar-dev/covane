import Foundation

/// Metadata read from `meta.json` inside a `covane publish --bundle` directory.
public struct PublishBundleMetadata: Codable, Sendable, Equatable {
    public static let fileName = "meta.json"

    public struct JUnitEntry: Codable, Sendable, Equatable {
        public let label: String?
        public let path: String

        public init(label: String? = nil, path: String) {
            self.label = label
            self.path = path
        }
    }

    public let title: String?
    public let pagesRef: String?
    public let published: String?
    public let remote: String?
    public let testsOutcome: String?
    public let reportOutcome: String?
    public let junit: [JUnitEntry]?
    public let timing: String?

    public init(
        title: String? = nil,
        pagesRef: String? = nil,
        published: String? = nil,
        remote: String? = nil,
        testsOutcome: String? = nil,
        reportOutcome: String? = nil,
        junit: [JUnitEntry]? = nil,
        timing: String? = nil
    ) {
        self.title = title
        self.pagesRef = pagesRef
        self.published = published
        self.remote = remote
        self.testsOutcome = testsOutcome
        self.reportOutcome = reportOutcome
        self.junit = junit
        self.timing = timing
    }

    /// Decodes bundle metadata from `meta.json` bytes.
    /// - Throws: `PublishBundleMetadataError.invalidJSON` when `json` is not valid metadata.
    public init(json: Data) throws {
        do {
            self = try JSONDecoder().decode(Self.self, from: json)
        } catch {
            throw PublishBundleMetadataError.invalidJSON(error.localizedDescription)
        }
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}

public enum PublishBundleMetadataError: Error, Equatable, CustomStringConvertible {
    case invalidJSON(String)
    case invalidOutcome(field: String, value: String)
    case invalidField(field: String, message: String)
    case pathOutsideBundle(field: String, path: String)

    public var description: String {
        switch self {
        case .invalidJSON(let detail):
            "Invalid \(PublishBundleMetadata.fileName): \(detail)"
        case .invalidOutcome(let field, let value):
            "Invalid \(field) in \(PublishBundleMetadata.fileName): \"\(value)\"."
        case .invalidField(let field, let message):
            "Invalid \(field) in \(PublishBundleMetadata.fileName): \(message)"
        case .pathOutsideBundle(let field, let path):
            "Invalid \(field) path in \(PublishBundleMetadata.fileName) (escapes bundle): \"\(path)\"."
        }
    }
}
