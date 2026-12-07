import CovaneCore
import Foundation

/// Publishes one commit's report on the Pages branch (DESIGN.md D9): the site goes to
/// `tests/<commit>/`, the history and the root redirect are rebuilt, and the result is
/// pushed. `CovaneCore` decides what goes where; this does the files and git.
struct Publisher {
    private static let redirectFileName = "index.html"
    private static let disablesJekyllFileName = ".nojekyll"

    let options: PublishOptions
    private let repository: Git

    init(options: PublishOptions, directory: URL? = nil) {
        self.options = options
        self.repository = Git(directory: directory)
    }

    /// - Returns: the sentence to tell the user.
    /// - Throws: `PublishError`, `CommandError` or `GitError`; the Pages branch is left as
    ///   it was.
    func publish() throws -> String {
        if options.outputDestination != nil {
            throw CommandError(message: "publish --output is not yet supported")
        }
        guard let targetRef = options.pagesRef, let pagesBranch = targetRef.branchName else {
            throw CommandError(message: "publish --pages-ref requires a branch ref")
        }
        guard options.remote == PublishOptions.defaultRemote else {
            throw CommandError(
                message: "publish --remote \(options.remote) is not yet supported; only "
                    + "\(PublishOptions.defaultRemote) is supported")
        }

        let commit =
            try options.commit
            ?? repository.run(["rev-parse", "HEAD"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let runFolder = try PublishedLayout.runFolder(forCommit: commit)
        let subject =
            try options.subject
            ?? repository.run(["log", "-1", "--format=%s"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let message = subject.isEmpty ? "Publish \(runFolder)" : "Publish \(runFolder): \(subject)"

        let worktree = try PagesWorktree.open(branch: pagesBranch, repository: repository)
        defer { worktree.close() }

        func stageAndCommit() throws -> Bool {
            try stage(in: worktree.directory, runFolder: runFolder, subject: subject)
            return try worktree.commitEverything(message: message)
        }
        guard try stageAndCommit() else { return unchanged }
        do {
            try worktree.push()
        } catch {
            // Replaying onto the other run's tests/index.html would conflict, so start
            // again from the remote's branch and rebuild everything.
            note("push rejected (\(error)); starting again from the remote's branch")
            try worktree.resetToRemoteTip()
            guard try stageAndCommit() else { return unchanged }
            do {
                try worktree.push()
            } catch {
                throw CommandError(
                    message: "cannot push to \(pagesBranch) on origin, even after "
                        + "starting again from its tip: \(error)")
            }
        }
        return "Published \(runFolder) on \(pagesBranch)"
    }

    private var unchanged: String {
        "Nothing changed on \(options.pagesRef.map { $0.branchName ?? $0.fullRef } ?? "output")"
    }

    private func note(_ text: String) {
        FileHandle.standardError.write(Data("covane: note: \(text)\n".utf8))
    }

    /// Rewrites the worktree's files for this run; commits nothing.
    private func stage(in root: URL, runFolder: String, subject: String) throws {
        let runsFolder = root.appendingPathComponent(PublishedLayout.runsFolder)
        let runURL = runsFolder.appendingPathComponent(runFolder)
        let earlierRuns =
            FileManager.default.fileExists(atPath: runsFolder.path)
            ? try readRuns(in: runsFolder).filter { $0.folder != runFolder } : []
        let retainedEarlier = Array(
            earlierRuns.sorted { $0.totals.date > $1.totals.date }
                .prefix(options.runsToKeep - 1))
        try? FileManager.default.removeItem(at: runURL)
        try writeRun(to: runURL, commit: runFolder, subject: subject, earlierRuns: retainedEarlier)

        let runs = try readRuns(in: runsFolder)
        let pruned = PublishedLayout.foldersToPrune(
            among: runs, keeping: options.runsToKeep, publishing: runFolder)
        for folder in pruned {
            try FileManager.default.removeItem(at: runsFolder.appendingPathComponent(folder))
        }
        let retainedRuns = runs.filter { !pruned.contains($0.folder) }
        try writeHistoryPage(
            title: options.title, runs: retainedRuns,
            to: runsFolder.appendingPathComponent("index.html"))

        try Data(
            RootRedirectPage(
                title: options.title,
                latestRunFolder: try HistoryPage(title: options.title, runs: retainedRuns)
                    .newestRunFolder
            ).html.utf8
        ).write(
            to: root.appendingPathComponent(Self.redirectFileName))
        try Data().write(to: root.appendingPathComponent(Self.disablesJekyllFileName))
    }

    /// The report folder as built, or the unavailable page when the outcomes say there is
    /// no report.
    private func writeRun(
        to folder: URL, commit: String, subject: String, earlierRuns: [HistoryRun]
    ) throws {
        if let reason = UnavailableReason.forOutcomes(
            tests: options.testsOutcome, report: options.reportOutcome)
        {
            let site = try UnavailableSite(
                title: options.title, reason: reason, commit: commit,
                subject: subject.isEmpty ? nil : subject, date: Date(),
                links: UnavailableLinks(runURL: options.runURL, publishedRuns: earlierRuns),
                results: readTestResults(availableJUnitFiles(options.junitInputs, note: note)),
                baseline: RunTotals.baseline(among: earlierRuns.map(\.totals)),
                timing: readTestTiming(options.testTimingPath))
            try write(site.files, to: folder)
            note("publishing an unavailable page: \(reason)")
            return
        }
        let site = URL(fileURLWithPath: options.siteFolder)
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
