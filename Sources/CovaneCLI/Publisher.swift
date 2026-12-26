import CovaneCore
import Foundation

/// Publishes one commit's report on the Pages branch (DECISIONS.md D9): the site goes to
/// `tests/<commit>/`, the history and the root redirect are rebuilt, and the result is
/// pushed. `CovaneCore` decides what goes where; this does the files and git.
struct Publisher {
    private static let redirectFileName = "index.html"
    private static let disablesJekyllFileName = ".nojekyll"

    let options: PublishOptions
    private let appearance: ReportAppearance?
    private let repository: Git
    private let directory: URL?
    private let cloudStorage: CloudStorage
    private let environment: [String: String]

    init(
        options: PublishOptions,
        appearance: ReportAppearance? = nil,
        directory: URL? = nil,
        cloudStorage: CloudStorage = CloudStorage(),
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) {
        self.options = options
        self.appearance = appearance
        self.directory = directory
        self.repository = Git(directory: directory)
        self.cloudStorage = cloudStorage
        self.environment = environment
    }

    /// Returns `true` when `first` and `second` resolve to the same path or one contains
    /// the other.
    static func pathsOverlap(
        _ first: String, _ second: String, relativeTo base: URL? = nil
    )
        -> Bool
    {
        let prefixA = normalizedFolderPrefix(first, relativeTo: base)
        let prefixB = normalizedFolderPrefix(second, relativeTo: base)
        return prefixA.hasPrefix(prefixB) || prefixB.hasPrefix(prefixA)
    }

    private static func normalizedFolderPrefix(_ path: String, relativeTo base: URL?) -> String {
        let basePath = base?.path ?? FileManager.default.currentDirectoryPath
        let baseURL = URL(fileURLWithPath: basePath, isDirectory: true)
        var current = URL(fileURLWithPath: path, relativeTo: baseURL).standardizedFileURL
        var trailingComponents: [String] = []
        let fm = FileManager.default
        while !fm.fileExists(atPath: current.path) {
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            trailingComponents.append(current.lastPathComponent)
            current = parent
        }
        var resolvedURL = current.resolvingSymlinksInPath().standardizedFileURL
        for component in trailingComponents.reversed() {
            resolvedURL.appendPathComponent(component)
        }
        let resolved = resolvedURL.standardizedFileURL.path
        var slashed = resolved.replacingOccurrences(of: "\\", with: "/")
        let chars = Array(slashed)
        if chars.count >= 3, chars[0].isASCII, chars[0].isLetter, chars[1] == ":", chars[2] == "/" {
            slashed = String(chars[0]).lowercased() + String(chars.dropFirst())
        }
        return slashed == "/" ? "/" : (slashed.hasSuffix("/") ? slashed : slashed + "/")
    }

    /// - Returns: the sentence to tell the user.
    /// - Throws: `PublishError`, `CommandError` or `GitError`; the Pages ref is left as
    ///   it was.
    func publish() throws -> String {
        let localOutputPath: String?
        let cloudTarget: CloudStorageTarget?
        switch options.outputDestination {
        case .directory(let path):
            if Self.pathsOverlap(options.siteFolder, path, relativeTo: directory) {
                throw CommandError(message: "publish --site and --output must not overlap")
            }
            localOutputPath = path
            cloudTarget = nil
        case .s3, .gcs, .azureBlob:
            localOutputPath = nil
            cloudTarget = try options.outputDestination.map(CloudStorageTarget.init)
        case nil:
            localOutputPath = nil
            cloudTarget = nil
        }

        let commit =
            try options.commit
            ?? repository.run(["rev-parse", "HEAD"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let runFolder = try PublishedLayout.runFolder(forCommit: commit)
        let subject = resolveSubject()

        guard let targetRef = options.pagesRef else {
            if let localOutputPath {
                let outputURL = resolvedURL(for: localOutputPath)
                try stage(in: outputURL, runFolder: runFolder, subject: subject)
                return "Published \(runFolder) to \(localOutputPath)"
            }
            if let cloudTarget {
                try publishToCloud(cloudTarget, runFolder: runFolder, subject: subject)
                return "Published \(runFolder) to \(cloudTarget.label)"
            }
            throw CommandError(message: "publish requires a Git ref or --output")
        }

        let refLabel = targetRef.branchName ?? targetRef.fullRef
        let message = subject.isEmpty ? "Publish \(runFolder)" : "Publish \(runFolder): \(subject)"
        let worktree = try PagesWorktree.open(
            ref: targetRef, remote: options.remote, repository: repository)
        defer { worktree.close() }

        func stageAndCommit() throws -> Bool {
            try stage(in: worktree.directory, runFolder: runFolder, subject: subject)
            return try worktree.commitEverything(message: message)
        }
        let exportedIfNeeded = {
            if let localOutputPath {
                try self.exportWorktree(
                    from: worktree.directory, to: self.resolvedURL(for: localOutputPath))
            }
            if let cloudTarget {
                try self.cloudStorage.mirrorDirectory(from: worktree.directory, to: cloudTarget)
                // The mirror sets no cache lifetime, so the badges go up again with theirs.
                try self.uploadBadges(from: worktree.directory, to: cloudTarget)
            }
        }
        guard try stageAndCommit() else {
            try exportedIfNeeded()
            return "Nothing changed on \(refLabel)"
        }
        do {
            try worktree.push()
        } catch {
            // Replaying onto the other run's tests/index.html would conflict, so start
            // again from the remote's ref and rebuild everything.
            note("push rejected (\(error)); starting again from the remote's ref")
            try worktree.resetToRemoteTip()
            guard try stageAndCommit() else {
                try exportedIfNeeded()
                return "Nothing changed on \(refLabel)"
            }
            do {
                try worktree.push()
            } catch {
                throw CommandError(
                    message: "cannot push to \(refLabel) on \(options.remote), even after "
                        + "starting again from its tip: \(error)")
            }
        }
        try exportedIfNeeded()
        return "Published \(runFolder) on \(refLabel)"
    }

    private func resolveSubject() -> String {
        if let explicitSubject = options.subject {
            return explicitSubject
        }
        do {
            return try repository.run(["log", "-1", "--format=%s"])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            note("cannot read commit subject from git (\(error)); using empty subject")
            return ""
        }
    }

    private func resolvedURL(for path: String) -> URL {
        guard let directory else { return URL(fileURLWithPath: path) }
        let baseURL = URL(fileURLWithPath: directory.path, isDirectory: true)
        return URL(fileURLWithPath: path, relativeTo: baseURL).standardizedFileURL
    }

    private func exportWorktree(from source: URL, to destination: URL) throws {
        let fm = FileManager.default
        let parent = destination.deletingLastPathComponent()
        try fm.createDirectory(at: parent, withIntermediateDirectories: true)
        let staging = parent.appendingPathComponent(".covane-export-\(UUID().uuidString)")
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        let items = try fm.contentsOfDirectory(at: source, includingPropertiesForKeys: nil)
        for item in items where item.lastPathComponent != ".git" {
            try fm.copyItem(at: item, to: staging.appendingPathComponent(item.lastPathComponent))
        }
        if fm.fileExists(atPath: destination.path) {
            try fm.removeItem(at: destination)
        }
        try fm.moveItem(at: staging, to: destination)
    }

    private func note(_ text: String) {
        let redacted = SecretRedactor.redact(text)
        FileHandle.standardError.write(Data("covane: note: \(redacted)\n".utf8))
    }

    private func publishToCloud(
        _ target: CloudStorageTarget, runFolder: String, subject: String
    ) throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-cloud-publish-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let runsFolder = tempRoot.appendingPathComponent(PublishedLayout.runsFolder)
        try FileManager.default.createDirectory(at: runsFolder, withIntermediateDirectories: true)
        try cloudStorage.fetchTotals(from: target, into: runsFolder)

        let pruned = try stage(in: tempRoot, runFolder: runFolder, subject: subject)

        // Upload the new run first, then update entry pages, and prune old runs last so
        // visitors never see a broken link or lose history if an upload step fails.
        try cloudStorage.uploadRunFolder(
            from: runsFolder.appendingPathComponent(runFolder),
            commitFolder: runFolder,
            to: target)
        try cloudStorage.uploadFile(
            from: runsFolder.appendingPathComponent(Self.redirectFileName),
            remoteRelativePath: "\(PublishedLayout.runsFolder)/\(Self.redirectFileName)",
            to: target)
        try cloudStorage.uploadFile(
            from: runsFolder.appendingPathComponent(HistoryPage.stylesheetPath),
            remoteRelativePath: "\(PublishedLayout.runsFolder)/\(HistoryPage.stylesheetPath)",
            to: target)
        try cloudStorage.uploadFile(
            from: runsFolder.appendingPathComponent(LatestRun.fileName),
            remoteRelativePath: "\(PublishedLayout.runsFolder)/\(LatestRun.fileName)",
            to: target)
        try cloudStorage.uploadFile(
            from: tempRoot.appendingPathComponent(Self.redirectFileName),
            remoteRelativePath: Self.redirectFileName,
            to: target)
        try uploadBadges(from: tempRoot, to: target)

        for folder in pruned {
            try cloudStorage.deleteRunFolder(folder, from: target)
        }
    }

    private func uploadBadges(from root: URL, to target: CloudStorageTarget) throws {
        for path in CoverageBadge.paths {
            try cloudStorage.uploadFile(
                from: root.appendingPathComponent(path), remoteRelativePath: path, to: target,
                headers: CoverageBadge.headers)
        }
    }

    /// Rewrites the worktree's files for this run; commits nothing.
    @discardableResult
    private func stage(in root: URL, runFolder: String, subject: String) throws -> [String] {
        let runsFolder = root.appendingPathComponent(PublishedLayout.runsFolder)
        let runURL = runsFolder.appendingPathComponent(runFolder)
        let earlierRuns =
            FileManager.default.fileExists(atPath: runsFolder.path)
            ? try readRuns(in: runsFolder).filter { $0.folder != runFolder } : []
        let retainedEarlier = Array(
            earlierRuns.sorted { $0.totals.date > $1.totals.date }
                .prefix(options.runsToKeep - 1))
        let fm = FileManager.default
        let stagingURL = runsFolder.appendingPathComponent(".staging-\(UUID().uuidString)")
        defer { try? fm.removeItem(at: stagingURL) }
        try writeRun(
            to: stagingURL, commit: runFolder, subject: subject, earlierRuns: retainedEarlier)
        if fm.fileExists(atPath: runURL.path) {
            try fm.removeItem(at: runURL)
        }
        try fm.moveItem(at: stagingURL, to: runURL)

        let runs = try readRuns(in: runsFolder)
        let pruned = PublishedLayout.foldersToPrune(
            among: runs, keeping: options.runsToKeep, publishing: runFolder)
        for folder in pruned {
            try FileManager.default.removeItem(at: runsFolder.appendingPathComponent(folder))
        }
        let retainedRuns = runs.filter { !pruned.contains($0.folder) }
        appearance?.seriesWarnings(for: retainedRuns.map(\.totals)).forEach { warn($0) }
        let historyPage = try writeHistoryPage(
            title: options.title, runs: retainedRuns,
            to: runsFolder.appendingPathComponent("index.html"), appearance: appearance)

        try Data(
            RootRedirectPage(
                title: options.title,
                latestRunFolder: historyPage.defaultCoverageRunFolder,
                icon: appearance?.icon
            ).html.utf8
        ).write(
            to: root.appendingPathComponent(Self.redirectFileName))
        try Data().write(to: root.appendingPathComponent(Self.disablesJekyllFileName))
        try writeBadges(for: retainedRuns, to: root)
        return pruned
    }

    /// Shows the run a new report would compare with, so a newest run without coverage
    /// leaves the badge as it was.
    private func writeBadges(for runs: [HistoryRun], to root: URL) throws {
        let badges = CoverageBadge.files(
            showing: RunTotals.baseline(among: runs.map(\.totals)),
            thresholds: appearance?.thresholds ?? .defaults)
        try write(badges, to: root)
    }

    /// The report folder as built, or the unavailable page when the outcomes say there is
    /// no report.
    private func writeRun(
        to folder: URL, commit: String, subject: String, earlierRuns: [HistoryRun]
    ) throws {
        if let reason = UnavailableReason.forOutcomes(
            tests: options.testsOutcome, report: options.reportOutcome)
        {
            let date = try reportDate(environment: environment)
            let runURL = CIRunURL.resolve(explicit: options.runURL, environment: environment)
            let site = try UnavailableSite(
                title: options.title, reason: reason, commit: commit,
                subject: subject.isEmpty ? nil : subject, date: date,
                links: UnavailableLinks(runURL: runURL, publishedRuns: earlierRuns),
                results: readTestResults(availableJUnitFiles(options.junitInputs, note: note)),
                baseline: RunTotals.baseline(among: earlierRuns.map(\.totals)),
                timing: readTestTimings(options.testTimingPaths), appearance: appearance)
            try write(site.files, to: folder)
            note("publishing an unavailable page: \(reason)")
            return
        }
        let site = resolvedURL(for: options.siteFolder)
        guard
            FileManager.default.fileExists(
                atPath: site.appendingPathComponent(RunTotals.fileName).path)
        else {
            throw CommandError(
                message:
                    "\(options.siteFolder) has no \(RunTotals.fileName), so it isn't a report site."
            )
        }
        try FileManager.default.createDirectory(
            at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: site, to: folder)
    }
}
