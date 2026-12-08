import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct CloudStorageTests {
    @Test func retriesTransientErrorsAndSucceedsWithoutSleepingInTests() throws {
        var attempts = 0
        var sleeps: [UInt64] = []
        let storage = CloudStorage(
            runner: { _, name in
                attempts += 1
                if attempts < 3 {
                    throw ProgramError(program: name, message: "503 ServiceUnavailable: timed out")
                }
                return (Data(), Data())
            },
            sleep: { sleeps.append($0) }
        )
        let target = CloudStorageTarget.s3(bucket: "cov-bucket", prefix: "ci", endpointURL: nil)
        try storage.uploadFile(
            from: URL(fileURLWithPath: "/tmp/index.html"),
            remoteRelativePath: "index.html",
            to: target
        )
        #expect(attempts == 3)
        #expect(sleeps.count == 2)
    }

    @Test func failsImmediatelyOnNonRetryableErrorAndRedactsSecrets() {
        var attempts = 0
        var sleeps: [UInt64] = []
        let storage = CloudStorage(
            runner: { _, name in
                attempts += 1
                throw ProgramError(
                    program: name,
                    message:
                        "403 Forbidden https://user:topsecret@storage.example.com?sig=abc123&AccountKey=secretkey"
                )
            },
            sleep: { sleeps.append($0) }
        )
        let target = CloudStorageTarget.s3(bucket: "cov-bucket", prefix: nil, endpointURL: nil)
        let error = #expect(throws: ProgramError.self) {
            try storage.uploadFile(
                from: URL(fileURLWithPath: "/tmp/index.html"),
                remoteRelativePath: "index.html",
                to: target
            )
        }
        #expect(attempts == 1)
        #expect(sleeps.isEmpty)
        let message = error?.message ?? ""
        #expect(!message.contains("topsecret"))
        #expect(!message.contains("abc123"))
        #expect(!message.contains("secretkey"))
        #expect(message.contains("***"))
    }

    @Test func gcpFetchTotalsTreatsNoMatchedObjectsAsEmptyOnlyAfterReachabilitySucceeds() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-gcs-empty-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        var commands: [[String]] = []
        let storage = CloudStorage(
            runner: { arguments, name in
                commands.append(arguments)
                if arguments == ["gcloud", "storage", "ls", "gs://my-bucket"] {
                    return (Data(), Data())
                }
                throw ProgramError(
                    program: name,
                    message: "ERROR: (gcloud.storage.ls) One or more URLs matched no objects."
                )
            },
            sleep: { _ in }
        )

        let target = CloudStorageTarget.gcs(bucket: "my-bucket", prefix: "covane")
        try storage.fetchTotals(from: target, into: tempRoot)
        #expect(
            commands == [
                ["gcloud", "storage", "ls", "gs://my-bucket"],
                ["gcloud", "storage", "ls", "gs://my-bucket/covane/tests/*/totals.json"],
            ])
        let entries = try FileManager.default.contentsOfDirectory(atPath: tempRoot.path)
        #expect(entries.isEmpty)
    }

    @Test func gcpFetchTotalsDownloadsListedRunTotalsIntoRunSubfolders() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-gcs-fetch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let totals = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        let totalsData = try totals.json()

        let storage = CloudStorage(
            runner: { arguments, _ in
                if arguments == ["gcloud", "storage", "ls", "gs://my-bucket"] {
                    return (Data(), Data())
                }
                if arguments == [
                    "gcloud", "storage", "ls", "gs://my-bucket/covane/tests/*/totals.json",
                ] {
                    return (
                        Data("gs://my-bucket/covane/tests/1111111/totals.json\n".utf8),
                        Data()
                    )
                }
                if arguments.count >= 5, arguments[0...2] == ["gcloud", "storage", "cp"] {
                    let localPath = arguments[4]
                    try totalsData.write(to: URL(fileURLWithPath: localPath))
                    return (Data(), Data())
                }
                throw ProgramError(program: "gcloud", message: "unexpected command: \(arguments)")
            },
            sleep: { _ in }
        )

        let target = CloudStorageTarget.gcs(bucket: "my-bucket", prefix: "covane")
        try storage.fetchTotals(from: target, into: tempRoot)
        let downloaded = tempRoot.appendingPathComponent("1111111/totals.json")
        #expect(FileManager.default.fileExists(atPath: downloaded.path))
    }

    @Test func azureReachabilityFailsWhenContainerDoesNotExist() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-az-missing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let storage = CloudStorage(
            runner: { _, _ in
                (Data(#"{"exists": false}"#.utf8), Data())
            },
            sleep: { _ in }
        )
        let target = CloudStorageTarget.azureBlob(
            account: "acct", container: "missing", prefix: nil,
            endpointSuffix: "blob.core.windows.net")
        #expect(throws: (any Error).self) {
            try storage.fetchTotals(from: target, into: tempRoot)
        }
    }

    @Test func azureFetchTotalsNormalizesNestedPrefixLayoutIntoLocalRunsDirectory() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-az-batch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let totals = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        let totalsData = try totals.json()

        let storage = CloudStorage(
            runner: { arguments, _ in
                if arguments.starts(with: ["az", "storage", "container", "exists"]) {
                    return (Data(#"{"exists": true}"#.utf8), Data())
                }
                if arguments.starts(with: ["az", "storage", "blob", "download-batch"]),
                    let destIndex = arguments.firstIndex(of: "--destination"),
                    destIndex + 1 < arguments.count
                {
                    let dest = URL(fileURLWithPath: arguments[destIndex + 1])
                    let nested = dest.appendingPathComponent("covane/tests/1111111")
                    try FileManager.default.createDirectory(
                        at: nested, withIntermediateDirectories: true)
                    try totalsData.write(to: nested.appendingPathComponent(RunTotals.fileName))
                    return (Data(), Data())
                }
                throw ProgramError(program: "az", message: "unexpected command: \(arguments)")
            },
            sleep: { _ in }
        )

        let target = CloudStorageTarget.azureBlob(
            account: "acct", container: "cov", prefix: "covane",
            endpointSuffix: "blob.core.windows.net")
        try storage.fetchTotals(from: target, into: tempRoot)
        #expect(
            FileManager.default.fileExists(
                atPath: tempRoot.appendingPathComponent("1111111/totals.json").path))
        #expect(
            !FileManager.default.fileExists(
                atPath: tempRoot.appendingPathComponent("covane").path))
    }

    @Test func cloudPublishedRunsReturnsNoNoticeOnCleanEmptyGCPBucket() throws {
        let storage = CloudStorage(
            runner: { arguments, name in
                if arguments == ["gcloud", "storage", "ls", "gs://empty-bucket"] {
                    return (Data(), Data())
                }
                throw ProgramError(
                    program: name,
                    message: "ERROR: (gcloud.storage.ls) One or more URLs matched no objects."
                )
            },
            sleep: { _ in }
        )
        var notes: [String] = []
        let result = cloudPublishedRuns(
            target: .gcs(bucket: "empty-bucket", prefix: nil),
            cloudStorage: storage,
            note: { notes.append($0) }
        )
        #expect(result.runs.isEmpty)
        #expect(result.notice == nil)
        #expect(notes.contains { $0.contains("no runs under tests/") })
    }

    @Test(arguments: [
        (prefix: String?(nil), runFolder: "tests"),
        (prefix: String?("covane"), runFolder: "covane"),
    ])
    func azureFetchTotalsPreservesRunFolderMatchingTestsOrFirstPrefixSegment(
        prefix: String?, runFolder: String
    ) throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-az-collide-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let totals = RunTotals(
            commit: runFolder, date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        let totalsData = try totals.json()

        var downloadDestination: String?
        let storage = CloudStorage(
            runner: { arguments, _ in
                if arguments.starts(with: ["az", "storage", "container", "exists"]) {
                    return (Data(#"{"exists": true}"#.utf8), Data())
                }
                if arguments.starts(with: ["az", "storage", "blob", "download-batch"]),
                    let destIndex = arguments.firstIndex(of: "--destination"),
                    destIndex + 1 < arguments.count
                {
                    downloadDestination = arguments[destIndex + 1]
                    let dest = URL(fileURLWithPath: arguments[destIndex + 1])
                    let prefixParts = (prefix ?? "").split(separator: "/").map(String.init)
                    var nested = dest
                    for part in prefixParts + ["tests", runFolder] {
                        nested.appendPathComponent(part)
                    }
                    try FileManager.default.createDirectory(
                        at: nested, withIntermediateDirectories: true)
                    try totalsData.write(to: nested.appendingPathComponent(RunTotals.fileName))
                    return (Data(), Data())
                }
                throw ProgramError(program: "az", message: "unexpected command: \(arguments)")
            },
            sleep: { _ in }
        )

        let target = CloudStorageTarget.azureBlob(
            account: "acct", container: "cov", prefix: prefix,
            endpointSuffix: "blob.core.windows.net")
        try storage.fetchTotals(from: target, into: tempRoot)
        #expect(
            FileManager.default.fileExists(
                atPath: tempRoot.appendingPathComponent("\(runFolder)/totals.json").path))
        if let downloadDestination {
            #expect(downloadDestination != tempRoot.path)
            #expect(!FileManager.default.fileExists(atPath: downloadDestination))
        }
    }

    @Test func runFolderFromListedTotalsURLRejectsUnsafeSegmentsAndKeepsValidSegment() {
        #expect(
            CloudStorage.runFolder(fromListedTotalsURL: "gs://bucket/tests/1111111/totals.json")
                == "1111111")
        let fullSHA = String(repeating: "a", count: 40)
        #expect(
            CloudStorage.runFolder(fromListedTotalsURL: "gs://bucket/tests/\(fullSHA)/totals.json")
                == fullSHA)
        #expect(
            CloudStorage.runFolder(fromListedTotalsURL: "gs://bucket/tests/../totals.json") == nil)
        #expect(
            CloudStorage.runFolder(fromListedTotalsURL: "gs://bucket/tests/./totals.json") == nil)
        #expect(
            CloudStorage.runFolder(fromListedTotalsURL: "gs://bucket/tests/.hidden/totals.json")
                == nil)
        #expect(
            CloudStorage.runFolder(
                fromListedTotalsURL: #"gs://bucket/tests/..\escape/totals.json"#) == nil)
    }

    @Test(arguments: [
        "ERROR: (gcloud.storage.ls) HTTPError 403: Access denied.",
        "ERROR: (gcloud.storage.ls) HTTPError 404: The specified bucket does not exist.",
    ])
    func gcpFetchTotalsFailsOnBucketReachabilityErrorAndDoesNotTreatItAsEmpty(
        errorMessage: String
    ) throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-gcs-reach-fail-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let storage = CloudStorage(
            runner: { _, name in
                throw ProgramError(program: name, message: errorMessage)
            },
            sleep: { _ in }
        )
        let target = CloudStorageTarget.gcs(bucket: "missing-or-denied", prefix: "covane")
        #expect(throws: ProgramError.self) {
            try storage.fetchTotals(from: target, into: tempRoot)
        }

        var notes: [String] = []
        let published = cloudPublishedRuns(
            target: target,
            cloudStorage: storage,
            note: { notes.append($0) }
        )
        #expect(published.runs.isEmpty)
        #expect(published.notice != nil)
        #expect(!notes.contains { $0.contains("no runs under tests/") })
    }
}
