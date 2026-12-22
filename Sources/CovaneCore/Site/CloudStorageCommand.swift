import Foundation

/// A cloud storage CLI invocation (`aws`, `gcloud`, or `az`) and its argument list.
public struct CloudStorageCommand: Sendable, Equatable {
    public let executable: String
    public let arguments: [String]

    public init(executable: String, arguments: [String]) {
        self.executable = executable
        self.arguments = arguments
    }
}

/// What a cloud store is told to serve an uploaded object with, in place of what its CLI
/// would guess.
public struct ObjectHeaders: Sendable, Equatable {
    public let contentType: String
    public let cacheControl: String

    public init(contentType: String, cacheControl: String) {
        self.contentType = contentType
        self.cacheControl = cacheControl
    }
}

/// Errors raised when converting a `PublishDestination` into a `CloudStorageTarget`.
public enum CloudStorageCommandError: Error, Sendable, Equatable, CustomStringConvertible {
    case localDirectoryNotSupported(String)

    public var description: String {
        switch self {
        case .localDirectoryNotSupported(let path):
            "Local directory destination \"\(path)\" does not use cloud storage CLI commands."
        }
    }
}

/// A validated cloud object-storage destination for building CLI commands.
public enum CloudStorageTarget: Sendable, Equatable {
    case s3(bucket: String, prefix: String?, endpointURL: String?)
    case gcs(bucket: String, prefix: String?)
    case azureBlob(account: String, container: String, prefix: String?, endpointSuffix: String)

    /// Creates a cloud target from `destination`, rejecting `.directory`.
    public init(_ destination: PublishDestination) throws {
        switch destination {
        case .directory(let path): throw CloudStorageCommandError.localDirectoryNotSupported(path)
        case .s3(let bucket, let prefix, let endpointURL):
            self = .s3(bucket: bucket, prefix: prefix, endpointURL: endpointURL)
        case .gcs(let bucket, let prefix):
            self = .gcs(bucket: bucket, prefix: prefix)
        case .azureBlob(let account, let container, let prefix, let suffix):
            self = .azureBlob(
                account: account, container: container, prefix: prefix, endpointSuffix: suffix)
        }
    }
}

extension CloudStorageCommand {
    private static let defaultAzureSuffix = "blob.core.windows.net"
    private static let gcsMirrorExclude = #"--exclude=^(\.git(/.*)?|\.nojekyll)$"#

    /// Checks bucket or container reachability before reading or writing objects.
    public static func reachabilityCheck(for target: CloudStorageTarget) -> CloudStorageCommand {
        switch target {
        case .s3(let bucket, _, let endpoint):
            aws(endpoint, ["s3", "ls", "s3://\(bucket)/"])
        case .gcs(let bucket, _):
            gcloud(["storage", "ls", "gs://\(bucket)"])
        case .azureBlob(let acct, let container, _, let suffix):
            az(acct, suffix, ["storage", "container", "exists", "--name", container])
        }
    }

    /// Downloads all `tests/*/totals.json` files into `localDir` (`aws`, `az`),
    /// or returns `nil` for `gcloud` (which uses `listTotals` + `downloadFile`).
    public static func fetchTotalsBatch(
        from target: CloudStorageTarget, into localDir: String
    ) -> CloudStorageCommand? {
        let runs = PublishedLayout.runsFolder
        let totals = RunTotals.fileName
        switch target {
        case .s3(let bucket, let prefix, let endpoint):
            return aws(
                endpoint,
                [
                    "s3", "sync", uri("s3", bucket, prefix, runs), localDir,
                    "--exclude", "*", "--include", "*/\(totals)",
                ])
        case .gcs:
            return nil
        case .azureBlob(let acct, let container, let prefix, let suffix):
            return az(
                acct, suffix,
                [
                    "storage", "blob", "download-batch", "--destination", localDir,
                    "--source", container, "--pattern", joined(prefix, runs, "*", totals),
                    "--overwrite",
                ])
        }
    }

    /// Lists remote `tests/*/totals.json` object URLs (`gcloud`), or returns `nil`.
    public static func listTotals(in target: CloudStorageTarget) -> CloudStorageCommand? {
        guard case .gcs(let bucket, let prefix) = target else { return nil }
        let targetURI = uri(
            "gs", bucket, prefix, PublishedLayout.runsFolder, "*", RunTotals.fileName)
        return gcloud(["storage", "ls", targetURI])
    }

    /// Downloads a single object at `remoteRelativePath` to `localPath`.
    public static func downloadFile(
        from target: CloudStorageTarget, remoteRelativePath: String, to localPath: String
    ) -> CloudStorageCommand {
        switch target {
        case .s3(let bucket, let prefix, let endpoint):
            aws(endpoint, ["s3", "cp", uri("s3", bucket, prefix, remoteRelativePath), localPath])
        case .gcs(let bucket, let prefix):
            gcloud(["storage", "cp", uri("gs", bucket, prefix, remoteRelativePath), localPath])
        case .azureBlob(let acct, let container, let prefix, let suffix):
            az(
                acct, suffix,
                [
                    "storage", "blob", "download", "--file", localPath,
                    "--container-name", container, "--name", joined(prefix, remoteRelativePath),
                ])
        }
    }

    /// Syncs `localDir` to `tests/<commitFolder>` with deletions scoped to that run.
    public static func uploadRunFolder(
        from localDir: String, commitFolder: String, to target: CloudStorageTarget
    ) -> CloudStorageCommand {
        let runs = PublishedLayout.runsFolder
        switch target {
        case .s3(let bucket, let prefix, let endpoint):
            return aws(
                endpoint,
                ["s3", "sync", localDir, uri("s3", bucket, prefix, runs, commitFolder), "--delete"])
        case .gcs(let bucket, let prefix):
            return gcloud([
                "storage", "rsync", localDir, uri("gs", bucket, prefix, runs, commitFolder),
                "--recursive", "--delete-unmatched-destination-objects",
            ])
        case .azureBlob(let acct, let container, let prefix, let suffix):
            return az(
                acct, suffix, endpointFlag: "--service-endpoint",
                [
                    "storage", "blob", "sync", "--source", localDir, "--container", container,
                    "--destination", joined(prefix, runs, commitFolder),
                    "--delete-destination", "true",
                ])
        }
    }

    /// Uploads a single file at `localPath` to `remoteRelativePath`, served with `headers`
    /// when given.
    public static func uploadFile(
        from localPath: String, remoteRelativePath: String, to target: CloudStorageTarget,
        headers: ObjectHeaders? = nil
    ) -> CloudStorageCommand {
        switch target {
        case .s3(let bucket, let prefix, let endpoint):
            aws(
                endpoint,
                ["s3", "cp", localPath, uri("s3", bucket, prefix, remoteRelativePath)]
                    + headerFlags(headers))
        case .gcs(let bucket, let prefix):
            gcloud(
                ["storage", "cp", localPath, uri("gs", bucket, prefix, remoteRelativePath)]
                    + headerFlags(headers))
        case .azureBlob(let acct, let container, let prefix, let suffix):
            az(
                acct, suffix,
                [
                    "storage", "blob", "upload", "--file", localPath,
                    "--container-name", container, "--name", joined(prefix, remoteRelativePath),
                    "--overwrite",
                ] + headerFlags(headers, cacheControlFlag: "--content-cache-control"))
        }
    }

    /// Deletes all objects under `tests/<folder>` when pruning old runs.
    public static func deleteRunFolder(
        _ folder: String, from target: CloudStorageTarget
    ) -> CloudStorageCommand {
        let runs = PublishedLayout.runsFolder
        switch target {
        case .s3(let bucket, let prefix, let endpoint):
            return aws(
                endpoint, ["s3", "rm", uri("s3", bucket, prefix, runs, folder), "--recursive"])
        case .gcs(let bucket, let prefix):
            return gcloud(["storage", "rm", uri("gs", bucket, prefix, runs, folder), "--recursive"])
        case .azureBlob(let acct, let container, let prefix, let suffix):
            return az(
                acct, suffix,
                [
                    "storage", "blob", "delete-batch", "--source", container,
                    "--pattern", joined(prefix, runs, folder, "*"),
                ])
        }
    }

    /// Mirrors `localDir` to the destination root/prefix, deleting unmatched remote
    /// objects and omitting `.git` and `.nojekyll`.
    public static func mirrorDirectory(
        from localDir: String, to target: CloudStorageTarget
    ) -> CloudStorageCommand {
        switch target {
        case .s3(let bucket, let prefix, let endpoint):
            return aws(
                endpoint,
                [
                    "s3", "sync", localDir, uri("s3", bucket, prefix), "--delete",
                    "--exclude", ".git/*", "--exclude", ".git", "--exclude", ".nojekyll",
                ])
        case .gcs(let bucket, let prefix):
            return gcloud([
                "storage", "rsync", localDir, uri("gs", bucket, prefix),
                "--recursive", "--delete-unmatched-destination-objects", gcsMirrorExclude,
            ])
        case .azureBlob(let acct, let container, let prefix, let suffix):
            let destPrefix = joined(prefix)
            let destArgs = destPrefix.isEmpty ? [] : ["--destination", destPrefix]
            return az(
                acct, suffix, endpointFlag: "--service-endpoint",
                ["storage", "blob", "sync", "--source", localDir, "--container", container]
                    + destArgs + [
                        "--delete-destination", "true", "--exclude-path", ".git;.nojekyll",
                    ])
        }
    }

    private static func headerFlags(
        _ headers: ObjectHeaders?, cacheControlFlag: String = "--cache-control"
    ) -> [String] {
        guard let headers else { return [] }
        return ["--content-type", headers.contentType, cacheControlFlag, headers.cacheControl]
    }

    private static func aws(_ endpoint: String?, _ args: [String]) -> CloudStorageCommand {
        let extra = endpoint.map { ["--endpoint-url", $0] } ?? []
        return CloudStorageCommand(executable: "aws", arguments: args + extra)
    }

    private static func gcloud(_ args: [String]) -> CloudStorageCommand {
        CloudStorageCommand(executable: "gcloud", arguments: args)
    }

    private static func az(
        _ account: String, _ suffix: String, endpointFlag: String = "--blob-endpoint",
        _ args: [String]
    ) -> CloudStorageCommand {
        let endpoint =
            suffix == defaultAzureSuffix ? [] : [endpointFlag, "https://\(account).\(suffix)"]
        return CloudStorageCommand(
            executable: "az", arguments: args + ["--account-name", account] + endpoint)
    }

    private static func joined(_ parts: String?...) -> String {
        joined(parts)
    }

    private static func joined(_ parts: [String?]) -> String {
        parts.compactMap { $0?.trimmingCharacters(in: CharacterSet(charactersIn: "/")) }
            .filter { !$0.isEmpty }
            .joined(separator: "/")
    }

    private static func uri(_ scheme: String, _ bucket: String, _ parts: String?...) -> String {
        let path = joined(parts)
        return path.isEmpty ? "\(scheme)://\(bucket)" : "\(scheme)://\(bucket)/\(path)"
    }
}
