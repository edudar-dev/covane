import CovaneCore
import Foundation

/// Executes `CloudStorageCommand` invocations with transient-error retries, secret
/// redaction, and bucket/container reachability checks.
struct CloudStorage {
    typealias CommandRunner =
        (_ arguments: [String], _ name: String) throws -> (output: Data, errors: Data)
    typealias SleepHandler = (_ seconds: UInt64) -> Void

    private static let maxRetries = 2

    private let runner: CommandRunner
    private let sleep: SleepHandler

    init(
        runner: @escaping CommandRunner = { try runProgram($0, name: $1) },
        sleep: @escaping SleepHandler = { Thread.sleep(forTimeInterval: TimeInterval($0)) }
    ) {
        self.runner = runner
        self.sleep = sleep
    }

    /// Downloads existing `tests/*/totals.json` files from `target` into `localRunsDir`.
    /// Verifies bucket/container reachability before treating an empty prefix as empty.
    func fetchTotals(from target: CloudStorageTarget, into localRunsDir: URL) throws {
        try verifyReachability(of: target)
        try FileManager.default.createDirectory(
            at: localRunsDir, withIntermediateDirectories: true)

        if case .azureBlob(_, _, let prefix, _) = target {
            let stagingDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("covane-az-staging-\(UUID().uuidString)")
            try FileManager.default.createDirectory(
                at: stagingDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: stagingDir) }

            if let batchCommand = CloudStorageCommand.fetchTotalsBatch(
                from: target, into: stagingDir.path)
            {
                _ = try runWithRetry(batchCommand)
                try normalizeAzureBatchDownload(
                    from: stagingDir, into: localRunsDir, prefix: prefix)
            }
            return
        }

        if let batchCommand = CloudStorageCommand.fetchTotalsBatch(
            from: target, into: localRunsDir.path)
        {
            _ = try runWithRetry(batchCommand)
            return
        }

        guard let listCommand = CloudStorageCommand.listTotals(in: target) else { return }
        let listOutput: Data
        do {
            listOutput = try runWithRetry(listCommand)
        } catch let error as ProgramError where Self.isGCSNoObjectsMatched(error.message) {
            return
        }

        let urls = String(decoding: listOutput, as: UTF8.self)
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        for objectURL in urls {
            guard let folder = Self.runFolder(fromListedTotalsURL: objectURL) else { continue }
            let folderURL = localRunsDir.appendingPathComponent(folder)
            try FileManager.default.createDirectory(
                at: folderURL, withIntermediateDirectories: true)
            let localFile = folderURL.appendingPathComponent(RunTotals.fileName)
            let remotePath = "\(PublishedLayout.runsFolder)/\(folder)/\(RunTotals.fileName)"
            _ = try runWithRetry(
                CloudStorageCommand.downloadFile(
                    from: target, remoteRelativePath: remotePath, to: localFile.path))
        }
    }

    /// Uploads a single run folder to `tests/<commitFolder>` with deletions scoped to it.
    func uploadRunFolder(
        from localDir: URL, commitFolder: String, to target: CloudStorageTarget
    ) throws {
        _ = try runWithRetry(
            CloudStorageCommand.uploadRunFolder(
                from: localDir.path, commitFolder: commitFolder, to: target))
    }

    /// Uploads a single file at `localFile` to `remoteRelativePath` under `target`.
    func uploadFile(
        from localFile: URL, remoteRelativePath: String, to target: CloudStorageTarget,
        headers: ObjectHeaders? = nil
    ) throws {
        _ = try runWithRetry(
            CloudStorageCommand.uploadFile(
                from: localFile.path, remoteRelativePath: remoteRelativePath, to: target,
                headers: headers))
    }

    /// Deletes all objects under `tests/<folder>` from `target`.
    func deleteRunFolder(_ folder: String, from target: CloudStorageTarget) throws {
        _ = try runWithRetry(CloudStorageCommand.deleteRunFolder(folder, from: target))
    }

    /// Mirrors `localDir` to `target`, deleting unmatched remote objects and excluding
    /// `.git` and `.nojekyll`.
    func mirrorDirectory(from localDir: URL, to target: CloudStorageTarget) throws {
        _ = try runWithRetry(CloudStorageCommand.mirrorDirectory(from: localDir.path, to: target))
    }

    private func verifyReachability(of target: CloudStorageTarget) throws {
        let output = try runWithRetry(CloudStorageCommand.reachabilityCheck(for: target))
        if case .azureBlob(_, let container, _, _) = target,
            Self.azureContainerMissing(in: output)
        {
            throw CommandError(
                message:
                    "Azure Storage container \"\(container)\" does not exist or is not accessible."
            )
        }
    }

    @discardableResult
    private func runWithRetry(_ command: CloudStorageCommand) throws -> Data {
        let fullArguments = [command.executable] + command.arguments
        for attempt in 0...Self.maxRetries {
            do {
                let (output, _) = try runner(fullArguments, command.executable)
                return output
            } catch let error as ProgramError {
                let redacted = SecretRedactor.redact(error.message)
                if CloudErrorClassifier.isTransient(error.message), attempt < Self.maxRetries {
                    sleep(UInt64(1 << attempt))
                    continue
                }
                throw ProgramError(program: error.program, message: redacted)
            } catch {
                throw CommandError(message: SecretRedactor.redact(error.localizedDescription))
            }
        }
        preconditionFailure("Retry loop exited unexpectedly")
    }

    private func normalizeAzureBatchDownload(
        from stagingDir: URL, into localRunsDir: URL, prefix: String?
    ) throws {
        let fm = FileManager.default
        let prefixParts = (prefix ?? "")
            .split(separator: "/")
            .map(String.init)
            .filter { !$0.isEmpty }
        var nestedRunsDir = stagingDir
        for part in prefixParts + [PublishedLayout.runsFolder] {
            nestedRunsDir.appendPathComponent(part)
        }
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: nestedRunsDir.path, isDirectory: &isDirectory),
            isDirectory.boolValue
        else { return }

        let children = try fm.contentsOfDirectory(
            at: nestedRunsDir, includingPropertiesForKeys: nil)
        for child in children {
            let destination = localRunsDir.appendingPathComponent(child.lastPathComponent)
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.moveItem(at: child, to: destination)
        }
    }

    private static func azureContainerMissing(in output: Data) -> Bool {
        let trimmed = String(decoding: output, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if trimmed.lowercased() == "false" {
            return true
        }
        if let object = try? JSONSerialization.jsonObject(with: output) as? [String: Any],
            let exists = object["exists"] as? Bool
        {
            return !exists
        }
        return false
    }

    private static func isGCSNoObjectsMatched(_ message: String) -> Bool {
        let lowered = message.lowercased()
        if lowered.contains("403")
            || lowered.contains("forbidden")
            || lowered.contains("permission")
            || lowered.contains("access denied")
            || lowered.contains("unauthorized")
        {
            return false
        }
        return lowered.contains("matched no objects")
            || lowered.contains("no urls matched")
            || lowered.contains("not found")
    }

    static func runFolder(fromListedTotalsURL rawURL: String) -> String? {
        let parts = rawURL.split(separator: "/").map(String.init)
        guard parts.count >= 3,
            parts[parts.count - 1] == RunTotals.fileName,
            parts[parts.count - 3] == PublishedLayout.runsFolder
        else { return nil }
        let folder = parts[parts.count - 2]
        guard (try? PublishedLayout.runFolder(forCommit: folder)) != nil else { return nil }
        return folder
    }
}

extension CloudStorageTarget {
    /// Human-readable destination URI without credentials.
    var label: String {
        switch self {
        case .s3(let bucket, let prefix, _):
            Self.formatURI(scheme: "s3", host: bucket, prefix: prefix)
        case .gcs(let bucket, let prefix):
            Self.formatURI(scheme: "gs", host: bucket, prefix: prefix)
        case .azureBlob(let account, let container, let prefix, let suffix):
            Self.formatURI(
                scheme: "https", host: "\(account).\(suffix)",
                prefix: [container, prefix].compactMap { $0 }.joined(separator: "/"))
        }
    }

    private static func formatURI(scheme: String, host: String, prefix: String?) -> String {
        let trimmed = prefix?.trimmingCharacters(in: CharacterSet(charactersIn: "/")) ?? ""
        return trimmed.isEmpty ? "\(scheme)://\(host)" : "\(scheme)://\(host)/\(trimmed)"
    }
}
