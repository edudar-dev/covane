import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

private let badgeNames = ["badge.svg", "badge-lines.svg", "badge-regions.svg"]

/// A temporary folder holding the report to publish and what it is published to.
private struct BadgeProject {
    /// Before any run these tests publish as unavailable, which is dated now.
    static let earlier = Date(timeIntervalSince1970: 1_700_000_000)
    static let later = earlier.addingTimeInterval(86_400)

    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("covane-publisher-badge-\(UUID().uuidString)")
    var site: URL { root.appendingPathComponent("site") }
    var output: URL { root.appendingPathComponent("published") }

    init() throws {
        try FileManager.default.createDirectory(at: site, withIntermediateDirectories: true)
        try Data("<html></html>".utf8).write(to: site.appendingPathComponent("index.html"))
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }

    /// A clone with a commit and an empty remote, for publishing to a Git ref.
    func makeRepository() throws -> URL {
        let origin = root.appendingPathComponent("origin.git")
        let repository = root.appendingPathComponent("repo")
        try Git(directory: root).run(["init", "--bare", origin.path])
        try Git(directory: root).run(["clone", origin.path, repository.path])
        try Git(directory: repository).run([
            "-c", "user.name=Test", "-c", "user.email=test@example.com", "-c",
            "commit.gpgsign=false", "commit", "--quiet", "--allow-empty", "-m", "Initial",
        ])
        return repository
    }

    /// Publishes a run with `covered` of 1000 lines to the output folder.
    func publishRun(
        _ commit: String, covered: Int, date: Date = earlier,
        appearance: ReportAppearance? = nil
    ) throws {
        try writeSite(commit: commit, covered: covered, date: date)
        try publish(commit, arguments: ["--output", output.path], appearance: appearance)
    }

    func publishUnavailableRun(_ commit: String, runsToKeep: Int = 100) throws {
        try publish(
            commit,
            arguments: [
                "--output", output.path, "--tests-outcome", "failure",
                "--report-outcome", "skipped", "--runs-to-keep", String(runsToKeep),
            ])
    }

    func writeSite(commit: String, covered: Int, date: Date) throws {
        let totals = RunTotals(
            commit: commit, date: date, tests: nil,
            files: [
                FileTotals(
                    relativePath: "Core/Model.swift",
                    lines: LineSummary(count: 1000, covered: covered))
            ])
        try totals.json().write(to: site.appendingPathComponent(RunTotals.fileName))
    }

    func publish(
        _ commit: String, arguments: [String], directory: URL? = nil,
        appearance: ReportAppearance? = nil, cloudStorage: CloudStorage = CloudStorage()
    ) throws {
        let options = try PublishOptions(
            arguments: ["--site", site.path, "--commit", commit, "--subject", "Run"] + arguments)
        _ = try Publisher(
            options: options, appearance: appearance, directory: directory ?? root,
            cloudStorage: cloudStorage
        ).publish()
    }

    func badge() throws -> String {
        try String(contentsOf: output.appendingPathComponent("badge-lines.svg"), encoding: .utf8)
    }
}

/// Stands in for `aws`, keeping where it wrote, in order, and what each `s3 cp` upload
/// left at its destination.
private final class FakeBucket {
    struct Upload {
        let contents: String
        let flags: [String]
    }

    private(set) var uploads: [String: Upload] = [:]
    private(set) var writtenPaths: [String] = []

    var storage: CloudStorage {
        CloudStorage(
            runner: { arguments, _ in
                if arguments.starts(with: ["aws", "s3", "sync"]) {
                    self.writtenPaths.append(arguments[4])
                }
                if arguments.starts(with: ["aws", "s3", "cp"]) {
                    self.writtenPaths.append(arguments[4])
                    self.uploads[arguments[4]] = Upload(
                        contents: try String(
                            contentsOf: URL(fileURLWithPath: arguments[3]), encoding: .utf8),
                        flags: Array(arguments.dropFirst(5)))
                }
                return (Data(), Data())
            },
            sleep: { _ in })
    }
}

@Suite struct PublisherBadgeTests {
    @Test func publishingToAFolderWritesTheBadgesAtItsRoot() throws {
        let project = try BadgeProject()
        defer { project.remove() }

        try project.publishRun("1111111", covered: 934)

        #expect(try project.badge().contains("<title>line coverage: 93.4%</title>"))
        for name in badgeNames {
            let path = project.output.appendingPathComponent(name).path
            #expect(FileManager.default.fileExists(atPath: path))
        }
    }

    @Test func publishingToAGitRefWritesTheBadgesAtItsRoot() throws {
        let project = try BadgeProject()
        defer { project.remove() }
        let repository = try project.makeRepository()
        let git = Git(directory: repository)
        try project.writeSite(commit: "1111111", covered: 934, date: BadgeProject.earlier)

        try project.publish(
            "1111111", arguments: ["--pages-ref", "covane-data"], directory: repository)

        try git.run(["fetch", "--quiet", "origin", "refs/heads/covane-data"])
        let rootFiles = try git.run(["ls-tree", "--name-only", "FETCH_HEAD"])
        #expect(Set(badgeNames).isSubset(of: rootFiles.split(separator: "\n").map(String.init)))
    }

    @Test func publishingToABucketUploadsEachBadgeAsAnImageWithAShortCacheLifetime() throws {
        let project = try BadgeProject()
        defer { project.remove() }
        try project.writeSite(commit: "1111111", covered: 934, date: BadgeProject.earlier)
        let bucket = FakeBucket()

        try project.publish(
            "1111111", arguments: ["--output", "s3://cov-bucket"], cloudStorage: bucket.storage)

        for name in badgeNames {
            let upload = try #require(bucket.uploads["s3://cov-bucket/\(name)"])
            #expect(upload.contents.hasPrefix("<svg"))
            #expect(
                upload.flags
                    == ["--content-type", "image/svg+xml", "--cache-control", "max-age=300"])
        }
    }

    /// A mirror sets no cache lifetime, so the badges have to go up again after it.
    @Test func publishingARefToABucketGivesTheMirroredBadgesTheirHeaders() throws {
        let project = try BadgeProject()
        defer { project.remove() }
        let repository = try project.makeRepository()
        try project.writeSite(commit: "1111111", covered: 934, date: BadgeProject.earlier)
        let bucket = FakeBucket()

        try project.publish(
            "1111111",
            arguments: ["--pages-ref", "covane-data", "--output", "s3://cov-bucket"],
            directory: repository, cloudStorage: bucket.storage)

        #expect(bucket.writtenPaths.first == "s3://cov-bucket")
        #expect(
            bucket.writtenPaths.dropFirst() == badgeNames.map { "s3://cov-bucket/\($0)" }[...])
        for name in badgeNames {
            let upload = try #require(bucket.uploads["s3://cov-bucket/\(name)"])
            #expect(
                upload.flags
                    == ["--content-type", "image/svg+xml", "--cache-control", "max-age=300"])
        }
    }

    @Test func badgeKeepsTheNewestCoverageWhenTheNewestRunHasNone() throws {
        let project = try BadgeProject()
        defer { project.remove() }
        try project.publishRun("2222222", covered: 934, date: BadgeProject.later)
        try project.publishRun("1111111", covered: 500, date: BadgeProject.earlier)

        try project.publishUnavailableRun("3333333")

        #expect(try project.badge().contains("<title>line coverage: 93.4%</title>"))
    }

    @Test func badgeSaysNoDataOnceNoRetainedRunHasCoverage() throws {
        let project = try BadgeProject()
        defer { project.remove() }
        try project.publishRun("1111111", covered: 934)

        try project.publishUnavailableRun("2222222", runsToKeep: 1)

        #expect(try project.badge().contains("<title>line coverage: no data</title>"))
    }

    @Test func badgeColourFollowsTheReportsThresholds() throws {
        let project = try BadgeProject()
        defer { project.remove() }
        let appearance = try ReportAppearance(
            settings: Data(#"{"coverageThresholds": {"high": 95, "medium": 94}}"#.utf8))

        try project.publishRun("1111111", covered: 934, appearance: appearance)

        #expect(try project.badge().contains(##"fill="#ff9b8c""##))
    }
}
