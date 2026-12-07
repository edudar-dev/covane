import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct PublisherTests {
    @Test(arguments: [Double?(5), nil])
    func publisherPublishesSiteAndUnavailableRunToPagesBranch(elapsed: Double?) throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-test-\(UUID().uuidString)")
        let originURL = tempRoot.appendingPathComponent("origin.git")
        let repoURL = tempRoot.appendingPathComponent("repo")
        let siteURL = tempRoot.appendingPathComponent("site")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Git(directory: tempRoot).run(["init", "--bare", originURL.path])
        try Git(directory: tempRoot).run(["clone", originURL.path, repoURL.path])
        let repoGit = Git(directory: repoURL)
        try repoGit.run(["config", "user.name", "Test"])
        try repoGit.run(["config", "user.email", "test@example.com"])
        try Data("readme".utf8).write(to: repoURL.appendingPathComponent("README.md"))
        try repoGit.run(["add", "README.md"])
        try repoGit.run(["commit", "--quiet", "-m", "Initial"])
        try repoGit.run(["push", "--quiet", "origin", "HEAD"])

        let totals = RunTotals(
            commit: "1111111",
            date: Date(timeIntervalSince1970: 1_796_000_000),
            tests: nil,
            files: []
        )
        try Data("<html></html>".utf8).write(to: siteURL.appendingPathComponent("index.html"))
        try totals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        let options = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--pages-branch", "gh-pages",
            "--title", "Covane",
            "--commit", "1111111",
            "--subject", "First run",
        ])
        let message = try Publisher(options: options, directory: repoURL).publish()
        #expect(message == "Published 1111111 on gh-pages")

        let timingURL = tempRoot.appendingPathComponent("timing.json")
        if let elapsed {
            try Data("{\"elapsedSeconds\":\(elapsed)}".utf8).write(to: timingURL)
        }
        let unavailableOptions = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--pages-branch", "gh-pages",
            "--title", "Covane",
            "--commit", "2222222",
            "--subject", "Failed tests",
            "--test-timing", timingURL.path,
            "--tests-outcome", "failure",
            "--report-outcome", "skipped",
        ])
        let unavailableMessage = try Publisher(options: unavailableOptions, directory: repoURL)
            .publish()
        #expect(unavailableMessage == "Published 2222222 on gh-pages")

        try repoGit.run(["fetch", "--quiet", "origin", "refs/heads/gh-pages"])
        let measuredJSON = try repoGit.run(["show", "FETCH_HEAD:tests/2222222/totals.json"])
        #expect(try RunTotals(json: Data(measuredJSON.utf8)).elapsedTestSeconds == elapsed)
        let history = try repoGit.run(["show", "FETCH_HEAD:tests/index.html"])
        #expect(history.contains("1111111"))
        #expect(history.contains("2222222"))
    }

    @Test func publisherPublishesBuiltSiteWhenTestsFailedAndReportSucceeded() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-failed-tests-\(UUID().uuidString)")
        let originURL = tempRoot.appendingPathComponent("origin.git")
        let repoURL = tempRoot.appendingPathComponent("repo")
        let siteURL = tempRoot.appendingPathComponent("site")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Git(directory: tempRoot).run(["init", "--bare", originURL.path])
        try Git(directory: tempRoot).run(["clone", originURL.path, repoURL.path])
        let repoGit = Git(directory: repoURL)
        try repoGit.run(["config", "user.name", "Test"])
        try repoGit.run(["config", "user.email", "test@example.com"])
        try Data("readme".utf8).write(to: repoURL.appendingPathComponent("README.md"))
        try repoGit.run(["add", "README.md"])
        try repoGit.run(["commit", "--quiet", "-m", "Initial"])
        try repoGit.run(["push", "--quiet", "origin", "HEAD"])

        let totals = RunTotals(
            commit: "3333333",
            date: Date(timeIntervalSince1970: 1_796_000_000),
            tests: TestCounts(total: 3, failed: 1, skipped: 0),
            files: []
        )
        let reportMarker = "built-report-with-failing-tests"
        try Data("<html><body>\(reportMarker)</body></html>".utf8)
            .write(to: siteURL.appendingPathComponent("index.html"))
        try totals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        let options = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--pages-branch", "gh-pages",
            "--title", "Covane",
            "--commit", "3333333",
            "--subject", "Failing test run",
            "--tests-outcome", "failure",
            "--report-outcome", "success",
        ])
        let message = try Publisher(options: options, directory: repoURL).publish()
        #expect(message == "Published 3333333 on gh-pages")

        try repoGit.run(["fetch", "--quiet", "origin", "refs/heads/gh-pages"])
        let publishedIndex = try repoGit.run(["show", "FETCH_HEAD:tests/3333333/index.html"])
        #expect(publishedIndex.contains(reportMarker))
        let publishedTotalsJSON = try repoGit.run(["show", "FETCH_HEAD:tests/3333333/totals.json"])
        let publishedTotals = try RunTotals(json: Data(publishedTotalsJSON.utf8))
        #expect(publishedTotals.unavailable == nil)
        #expect(publishedTotals.tests == TestCounts(total: 3, failed: 1, skipped: 0))
    }

    @Test func publisherUploadsCloudOutputInSafeOrderAndPrunesOldRuns() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-cloud-order-\(UUID().uuidString)")
        let siteURL = tempRoot.appendingPathComponent("site")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let oldTotals = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        let midTotals = RunTotals(
            commit: "2222222", date: Date(timeIntervalSince1970: 1_796_086_400), tests: nil,
            files: [])
        let newTotals = RunTotals(
            commit: "3333333", date: Date(timeIntervalSince1970: 1_796_172_800), tests: nil,
            files: [])
        try Data("<html>new</html>".utf8).write(to: siteURL.appendingPathComponent("index.html"))
        try newTotals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        var recordedCommands: [[String]] = []
        let storage = CloudStorage(
            runner: { arguments, _ in
                recordedCommands.append(arguments)
                if arguments.count >= 4, arguments[0...2] == ["aws", "s3", "sync"],
                    arguments[3] == "s3://cov-bucket/covane/tests"
                {
                    let localTests = URL(fileURLWithPath: arguments[4])
                    for (folder, totals) in [("1111111", oldTotals), ("2222222", midTotals)] {
                        let dir = localTests.appendingPathComponent(folder)
                        try FileManager.default.createDirectory(
                            at: dir, withIntermediateDirectories: true)
                        try totals.json().write(to: dir.appendingPathComponent(RunTotals.fileName))
                    }
                }
                return (Data(), Data())
            },
            sleep: { _ in }
        )

        let options = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--output", "s3://cov-bucket/covane",
            "--title", "Covane",
            "--commit", "3333333",
            "--subject", "Cloud run",
            "--runs-to-keep", "2",
        ])
        let message = try Publisher(options: options, cloudStorage: storage).publish()
        #expect(message == "Published 3333333 to s3://cov-bucket/covane")

        // Verify exact safe upload order:
        // 0: reachability check, 1: fetchTotalsBatch,
        // 2: uploadRunFolder (tests/3333333),
        // 3: uploadFile (tests/index.html), 4: uploadFile (tests/report.css), 5: uploadFile (index.html),
        // 6: deleteRunFolder (tests/1111111).
        #expect(recordedCommands.count == 7)
        #expect(recordedCommands[2].starts(with: ["aws", "s3", "sync"]))
        #expect(recordedCommands[2].contains("s3://cov-bucket/covane/tests/3333333"))
        #expect(recordedCommands[2].contains("--delete"))
        #expect(recordedCommands[3].starts(with: ["aws", "s3", "cp"]))
        #expect(recordedCommands[3].contains("s3://cov-bucket/covane/tests/index.html"))
        #expect(recordedCommands[4].starts(with: ["aws", "s3", "cp"]))
        #expect(recordedCommands[4].contains("s3://cov-bucket/covane/tests/report.css"))
        #expect(recordedCommands[5].starts(with: ["aws", "s3", "cp"]))
        #expect(recordedCommands[5].contains("s3://cov-bucket/covane/index.html"))
        #expect(!recordedCommands.flatMap { $0 }.contains { $0.hasSuffix(".nojekyll") })
        #expect(recordedCommands[6].starts(with: ["aws", "s3", "rm"]))
        #expect(recordedCommands[6].contains("s3://cov-bucket/covane/tests/1111111"))
    }

    @Test func publisherMirrorsPushedAndUnchangedBranchToCloudOutput() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-branch-cloud-\(UUID().uuidString)")
        let originURL = tempRoot.appendingPathComponent("origin.git")
        let repoURL = tempRoot.appendingPathComponent("repo")
        let siteURL = tempRoot.appendingPathComponent("site")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Git(directory: tempRoot).run(["init", "--bare", originURL.path])
        try Git(directory: tempRoot).run(["clone", originURL.path, repoURL.path])
        let repoGit = Git(directory: repoURL)
        try repoGit.run(["config", "user.name", "Test"])
        try repoGit.run(["config", "user.email", "test@example.com"])
        try Data("readme".utf8).write(to: repoURL.appendingPathComponent("README.md"))
        try repoGit.run(["add", "README.md"])
        try repoGit.run(["commit", "--quiet", "-m", "Initial"])
        try repoGit.run(["push", "--quiet", "origin", "HEAD"])

        let totals = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        try Data("<html>branch</html>".utf8).write(to: siteURL.appendingPathComponent("index.html"))
        try totals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        var mirrorCount = 0
        let storage = CloudStorage(
            runner: { arguments, _ in
                if arguments.starts(with: ["gcloud", "storage", "rsync"]) {
                    mirrorCount += 1
                    #expect(arguments.contains("gs://cov-bucket/covane"))
                    #expect(arguments.contains("--delete-unmatched-destination-objects"))
                }
                return (Data(), Data())
            },
            sleep: { _ in }
        )

        let options = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--pages-branch", "gh-pages",
            "--output", "gs://cov-bucket/covane",
            "--title", "Covane",
            "--commit", "1111111",
            "--subject", "First run",
        ])
        let firstMessage = try Publisher(
            options: options, directory: repoURL, cloudStorage: storage
        ).publish()
        #expect(firstMessage == "Published 1111111 on gh-pages")
        #expect(mirrorCount == 1)

        // Second publish with identical content: branch is unchanged, mirror still runs.
        let secondMessage = try Publisher(
            options: options, directory: repoURL, cloudStorage: storage
        ).publish()
        #expect(secondMessage == "Nothing changed on gh-pages")
        #expect(mirrorCount == 2)
    }

    @Test func publisherFailsHardOnCloudStorageError() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-cloud-fail-\(UUID().uuidString)")
        let siteURL = tempRoot.appendingPathComponent("site")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let storage = CloudStorage(
            runner: { _, name in
                throw ProgramError(program: name, message: "403 AccessDenied")
            },
            sleep: { _ in }
        )
        let options = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--output", "s3://cov-bucket/covane",
            "--commit", "1111111",
            "--subject", "Test",
        ])
        #expect(throws: ProgramError.self) {
            try Publisher(options: options, cloudStorage: storage).publish()
        }
    }

    @Test func publisherRejectsOverlappingSiteAndLocalOutput() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-overlap-\(UUID().uuidString)")
        let siteURL = tempRoot.appendingPathComponent("site")
        let nestedURL = siteURL.appendingPathComponent("published")
        try FileManager.default.createDirectory(at: nestedURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        for (site, output) in [
            (siteURL.path, siteURL.path),
            (siteURL.path, nestedURL.path),
            (nestedURL.path, siteURL.path),
        ] {
            let options = try PublishOptions(arguments: [
                "--site", site, "--output", output, "--commit", "1111111", "--subject", "Test",
            ])
            let error = #expect(throws: CommandError.self) {
                try Publisher(options: options).publish()
            }
            #expect(error?.message.contains("overlap") == true)
        }
    }

    @Test func publisherPublishesStandaloneLocalOutputWithoutGit() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-local-\(UUID().uuidString)")
        let siteURL = tempRoot.appendingPathComponent("site")
        let outputURL = tempRoot.appendingPathComponent("published")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outputURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Data("covane.example.com".utf8).write(to: outputURL.appendingPathComponent("CNAME"))

        let firstTotals = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        try Data("<html>first</html>".utf8).write(to: siteURL.appendingPathComponent("index.html"))
        try firstTotals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        let firstOptions = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--output", outputURL.path,
            "--title", "Covane",
            "--commit", "1111111",
            "--runs-to-keep", "1",
        ])
        let firstMessage = try Publisher(options: firstOptions, directory: tempRoot).publish()
        #expect(firstMessage.contains("1111111"))

        let secondTotals = RunTotals(
            commit: "2222222", date: Date(timeIntervalSince1970: 1_796_086_400), tests: nil,
            files: [])
        try Data("<html>second</html>".utf8)
            .write(to: siteURL.appendingPathComponent("index.html"))
        try secondTotals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        let secondOptions = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--output", outputURL.path,
            "--title", "Covane",
            "--commit", "2222222",
            "--runs-to-keep", "1",
        ])
        _ = try Publisher(options: secondOptions, directory: tempRoot).publish()

        #expect(
            !FileManager.default.fileExists(
                atPath: outputURL.appendingPathComponent("tests/1111111").path))
        #expect(
            FileManager.default.fileExists(
                atPath: outputURL.appendingPathComponent("tests/2222222/index.html").path))
        #expect(
            FileManager.default.fileExists(
                atPath: outputURL.appendingPathComponent("tests/index.html").path))
        #expect(
            FileManager.default.fileExists(
                atPath: outputURL.appendingPathComponent("tests/report.css").path))
        #expect(
            FileManager.default.fileExists(
                atPath: outputURL.appendingPathComponent("index.html").path))
        #expect(
            FileManager.default.fileExists(
                atPath: outputURL.appendingPathComponent(".nojekyll").path))
        let cname = try String(
            contentsOf: outputURL.appendingPathComponent("CNAME"), encoding: .utf8)
        #expect(cname == "covane.example.com")
    }

    @Test func publisherExportsCustomRefAndUnchangedBranchToLocalOutput() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-ref-export-\(UUID().uuidString)")
        let remoteURL = tempRoot.appendingPathComponent("remote.git")
        let repoURL = tempRoot.appendingPathComponent("repo")
        let siteURL = tempRoot.appendingPathComponent("site")
        let outputURL = tempRoot.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        try Git(directory: tempRoot).run(["init", "--bare", remoteURL.path])
        try Git(directory: tempRoot).run(["clone", remoteURL.path, repoURL.path])
        let repoGit = Git(directory: repoURL)
        try repoGit.run(["config", "user.name", "Test"])
        try repoGit.run(["config", "user.email", "test@example.com"])
        try Data("readme".utf8).write(to: repoURL.appendingPathComponent("README.md"))
        try repoGit.run(["add", "README.md"])
        try repoGit.run(["commit", "--quiet", "-m", "Initial"])
        try repoGit.run(["remote", "rename", "origin", "mirror"])
        try repoGit.run(["push", "--quiet", "mirror", "HEAD"])

        // Pre-seed refs/covane/pages with a CNAME file.
        let seedWorktree = try PagesWorktree.open(
            ref: GitRef("refs/covane/pages"), remote: "mirror", repository: repoGit)
        try Data("docs.example.com".utf8)
            .write(to: seedWorktree.directory.appendingPathComponent("CNAME"))
        _ = try seedWorktree.commitEverything(message: "Seed CNAME")
        try seedWorktree.push()
        seedWorktree.close()

        let totals = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        try Data("<html></html>".utf8).write(to: siteURL.appendingPathComponent("index.html"))
        try totals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        let options = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--pages-ref", "refs/covane/pages",
            "--remote", "mirror",
            "--output", outputURL.path,
            "--title", "Covane",
            "--commit", "1111111",
            "--subject", "First",
        ])
        let firstMsg = try Publisher(options: options, directory: repoURL).publish()
        #expect(firstMsg == "Published 1111111 on refs/covane/pages")
        #expect(
            !FileManager.default.fileExists(
                atPath: outputURL.appendingPathComponent(".git").path))
        #expect(
            FileManager.default.fileExists(
                atPath: outputURL.appendingPathComponent(".nojekyll").path))
        #expect(
            try String(contentsOf: outputURL.appendingPathComponent("CNAME"), encoding: .utf8)
                == "docs.example.com")

        // Write a stale file in outputURL, then re-run with identical site (unchanged branch).
        try Data("stale".utf8).write(to: outputURL.appendingPathComponent("stale.txt"))
        let secondMsg = try Publisher(options: options, directory: repoURL).publish()
        #expect(secondMsg == "Nothing changed on refs/covane/pages")
        #expect(
            !FileManager.default.fileExists(
                atPath: outputURL.appendingPathComponent("stale.txt").path))
        #expect(
            FileManager.default.fileExists(
                atPath: outputURL.appendingPathComponent("tests/1111111/index.html").path))
    }

    @Test func publisherPreservesExistingLocalRunWhenRepublishFails() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-preserve-\(UUID().uuidString)")
        let siteURL = tempRoot.appendingPathComponent("site")
        let outputURL = tempRoot.appendingPathComponent("published")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let totals = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        let originalMarker = "original-run-html"
        try Data("<html>\(originalMarker)</html>".utf8)
            .write(to: siteURL.appendingPathComponent("index.html"))
        try totals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        let initialOptions = try PublishOptions(arguments: [
            "--site", siteURL.path,
            "--output", outputURL.path,
            "--title", "Covane",
            "--commit", "1111111",
        ])
        _ = try Publisher(options: initialOptions, directory: tempRoot).publish()

        // Remove totals.json so a re-publish of the same commit fails in writeRun.
        try FileManager.default.removeItem(at: siteURL.appendingPathComponent(RunTotals.fileName))
        #expect(throws: CommandError.self) {
            try Publisher(options: initialOptions, directory: tempRoot).publish()
        }

        let preservedHTML = try String(
            contentsOf: outputURL.appendingPathComponent("tests/1111111/index.html"),
            encoding: .utf8)
        #expect(preservedHTML.contains(originalMarker))
        let runsEntries = try FileManager.default.contentsOfDirectory(
            atPath: outputURL.appendingPathComponent("tests").path)
        #expect(!runsEntries.contains { $0.hasPrefix(".staging-") })
    }

    @Test func publisherRejectsSymlinkedSiteWithNonExistentNestedOutput() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-symlink-overlap-\(UUID().uuidString)")
        let realSiteURL = tempRoot.appendingPathComponent("real-site")
        let symlinkSiteURL = tempRoot.appendingPathComponent("site-link")
        try FileManager.default.createDirectory(at: realSiteURL, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: symlinkSiteURL, withDestinationURL: realSiteURL)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let nestedNonExistentOutput = realSiteURL.appendingPathComponent("nested/published")
        let options = try PublishOptions(arguments: [
            "--site", symlinkSiteURL.path,
            "--output", nestedNonExistentOutput.path,
            "--commit", "1111111",
            "--subject", "Test",
        ])
        let error = #expect(throws: CommandError.self) {
            try Publisher(options: options).publish()
        }
        #expect(error?.message.contains("overlap") == true)
    }

    @Test func pathsOverlapResolvesRelativePathInsideDirectoryWithoutTrailingSlash() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-rel-overlap-\(UUID().uuidString)")
        let repoURL = tempRoot.appendingPathComponent("repo")
        try FileManager.default.createDirectory(at: repoURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        #expect(
            Publisher.pathsOverlap(
                "site", repoURL.appendingPathComponent("site").path, relativeTo: repoURL))
        #expect(
            !Publisher.pathsOverlap(
                "site", tempRoot.appendingPathComponent("site").path, relativeTo: repoURL))
    }

    @Test func publisherPublishesRelativeSiteAndOutputInsideDirectoryWithoutTrailingSlash() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-publisher-rel-publish-\(UUID().uuidString)")
        let repoURL = tempRoot.appendingPathComponent("repo")
        let siteURL = repoURL.appendingPathComponent("site")
        try FileManager.default.createDirectory(at: siteURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let totals = RunTotals(
            commit: "1111111", date: Date(timeIntervalSince1970: 1_796_000_000), tests: nil,
            files: [])
        try Data("<html>relative</html>".utf8)
            .write(to: siteURL.appendingPathComponent("index.html"))
        try totals.json().write(to: siteURL.appendingPathComponent(RunTotals.fileName))

        let options = try PublishOptions(arguments: [
            "--site", "site",
            "--output", "published",
            "--title", "Covane",
            "--commit", "1111111",
        ])
        let message = try Publisher(options: options, directory: repoURL).publish()
        #expect(message.contains("1111111"))
        #expect(
            FileManager.default.fileExists(
                atPath: repoURL.appendingPathComponent("published/tests/1111111/index.html").path))
    }
}
