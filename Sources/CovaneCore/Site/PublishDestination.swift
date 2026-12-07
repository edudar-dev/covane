import Foundation

/// Where `covane publish` writes the generated site and `covane --published` reads
/// baseline history from: a local directory or a cloud object-storage prefix.
public enum PublishDestination: Sendable, Equatable {
    case directory(String)
    case s3(bucket: String, prefix: String?, endpointURL: String?)
    case gcs(bucket: String, prefix: String?)
    case azureBlob(account: String, container: String, prefix: String?, endpointSuffix: String)

    /// Parses a local path or cloud storage URL into a validated destination.
    /// - Throws: `PublishDestinationError` when the path is empty or the URL scheme, host,
    ///   bucket, or container is invalid.
    public init(parsing raw: String) throws {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw PublishDestinationError.emptyPath
        }
        guard trimmed.contains("://") else {
            self = .directory(Self.normalizeLocalPath(trimmed))
            return
        }
        guard let url = URL(string: trimmed), let scheme = url.scheme?.lowercased() else {
            throw PublishDestinationError.invalidURL(raw)
        }
        let segments = url.path.split(separator: "/").map(String.init)
        switch scheme {
        case "s3":
            guard let bucket = url.host, !bucket.isEmpty else {
                throw PublishDestinationError.missingBucketOrContainer(raw)
            }
            self = .s3(bucket: bucket, prefix: Self.joinPrefix(segments[...]), endpointURL: nil)
        case "gs":
            guard let bucket = url.host, !bucket.isEmpty else {
                throw PublishDestinationError.missingBucketOrContainer(raw)
            }
            self = .gcs(bucket: bucket, prefix: Self.joinPrefix(segments[...]))
        case "wasbs":
            guard let rawHost = url.host, !rawHost.isEmpty else {
                throw PublishDestinationError.invalidURL(raw)
            }
            guard let container = url.user, !container.isEmpty else {
                throw PublishDestinationError.missingBucketOrContainer(raw)
            }
            let (account, suffix) = try Self.parseAzureHost(rawHost)
            self = .azureBlob(
                account: account, container: container,
                prefix: Self.joinPrefix(segments[...]), endpointSuffix: suffix)
        case "https":
            self = try Self.parseHTTPS(url: url, raw: raw, segments: segments)
        default:
            throw PublishDestinationError.unsupportedScheme(scheme)
        }
    }

    private static func normalizeLocalPath(_ path: String) -> String {
        var result = path
        while result.count > 1, let last = result.last, last == "/" || last == "\\" {
            // Preserve Windows drive root such as "C:\" or "C:/".
            if result.count == 3, result.dropFirst().first == ":" {
                break
            }
            result.removeLast()
        }
        return result
    }

    private static func joinPrefix(_ segments: ArraySlice<String>) -> String? {
        segments.isEmpty ? nil : segments.joined(separator: "/")
    }

    private static func parseAzureHost(_ host: String) throws -> (account: String, suffix: String) {
        let lowered = host.lowercased()
        guard let range = lowered.range(of: ".blob.core.") else {
            throw PublishDestinationError.unrecognizedHost(host)
        }
        let account = String(lowered[..<range.lowerBound])
        let regionSuffix = String(lowered[range.upperBound...])
        guard !account.isEmpty, !regionSuffix.isEmpty else {
            throw PublishDestinationError.unrecognizedHost(host)
        }
        return (account, "blob.core.\(regionSuffix)")
    }

    private static func parseHTTPS(
        url: URL, raw: String, segments: [String]
    ) throws -> PublishDestination {
        guard let rawHost = url.host, !rawHost.isEmpty else {
            throw PublishDestinationError.invalidURL(raw)
        }
        let host = rawHost.lowercased()
        if host == "storage.googleapis.com" {
            guard let bucket = segments.first else {
                throw PublishDestinationError.missingBucketOrContainer(raw)
            }
            return .gcs(bucket: bucket, prefix: joinPrefix(segments.dropFirst()))
        }
        if host.hasSuffix(".r2.cloudflarestorage.com"),
            host.count > ".r2.cloudflarestorage.com".count
        {
            guard let bucket = segments.first else {
                throw PublishDestinationError.missingBucketOrContainer(raw)
            }
            return .s3(
                bucket: bucket, prefix: joinPrefix(segments.dropFirst()),
                endpointURL: "https://\(rawHost)")
        }
        if host.contains(".blob.core.") {
            let (account, suffix) = try parseAzureHost(rawHost)
            guard let container = segments.first else {
                throw PublishDestinationError.missingBucketOrContainer(raw)
            }
            return .azureBlob(
                account: account, container: container,
                prefix: joinPrefix(segments.dropFirst()), endpointSuffix: suffix)
        }
        if isPathStyleS3Host(host) {
            guard let bucket = segments.first else {
                throw PublishDestinationError.missingBucketOrContainer(raw)
            }
            return .s3(bucket: bucket, prefix: joinPrefix(segments.dropFirst()), endpointURL: nil)
        }
        if host.hasSuffix(".amazonaws.com"), let bucket = s3VirtualHostBucket(from: host) {
            return .s3(bucket: bucket, prefix: joinPrefix(segments[...]), endpointURL: nil)
        }
        throw PublishDestinationError.unrecognizedHost(rawHost)
    }

    private static func isPathStyleS3Host(_ host: String) -> Bool {
        if host == "s3.amazonaws.com" {
            return true
        }
        let prefix = "s3."
        let suffix = ".amazonaws.com"
        guard host.hasPrefix(prefix), host.hasSuffix(suffix),
            host.count >= prefix.count + suffix.count
        else {
            return false
        }
        let region = host.dropFirst(prefix.count).dropLast(suffix.count)
        return !region.isEmpty && !region.contains(".")
    }

    private static func s3VirtualHostBucket(from host: String) -> String? {
        let base = String(host.dropLast(".amazonaws.com".count))
        if base.hasSuffix(".s3") {
            let bucket = String(base.dropLast(".s3".count))
            return bucket.isEmpty ? nil : bucket
        }
        if let range = base.range(of: ".s3.", options: .backwards) {
            let bucket = String(base[..<range.lowerBound])
            let region = String(base[range.upperBound...])
            return (!bucket.isEmpty && !region.isEmpty && !region.contains(".")) ? bucket : nil
        }
        return nil
    }
}

/// Errors raised when parsing a `PublishDestination`.
public enum PublishDestinationError: Error, Sendable, Equatable, CustomStringConvertible {
    case emptyPath
    case invalidURL(String)
    case unsupportedScheme(String)
    case unrecognizedHost(String)
    case missingBucketOrContainer(String)

    public var description: String {
        switch self {
        case .emptyPath:
            "Publish destination path must not be empty."
        case .invalidURL(let raw):
            "\"\(raw)\" is not a valid publish destination URL."
        case .unsupportedScheme(let scheme):
            "Unsupported destination scheme \"\(scheme)://\"; use s3://, gs://, wasbs://, https://, or a local path."
        case .unrecognizedHost(let host):
            "Unrecognized cloud storage host \"\(host)\"."
        case .missingBucketOrContainer(let raw):
            "Missing bucket or container name in destination \"\(raw)\"."
        }
    }
}
