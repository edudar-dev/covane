import CovaneCore
import Foundation

/// The runs published on a branch of the repository the command runs in (DESIGN.md D6,
/// D9), read with `git` from the branch's `origin` copy. Anything that stops a run from
/// being read is reported on stderr as a note and the run is left out.
struct PagesBranch {
    private static let runsFolder = PublishedLayout.runsFolder

    let ref: GitRef
    let remote: String
    private let note: (String) -> Void
    private let git: Git

    init(
        ref: GitRef, remote: String = ReportOptions.defaultRemote, repository: Git = Git(),
        note: @escaping (String) -> Void
    ) {
        self.ref = ref
        self.remote = remote
        self.git = repository
        self.note = note
    }

    private static let unavailableNotice = "Published baseline could not be loaded."
    private static let unreadableRunsNotice = "Published baseline runs could not be read."

    /// Loads published runs from `ref` on `remote`. Returns a safe UI notice only when
    /// fetching or listing failed, or when discovered runs could not be read.
    func loadRuns() -> (runs: [RunTotals], notice: String?) {
        let refLabel = ref.branchName ?? ref.fullRef
        do {
            try git.run(["fetch", "--quiet", remote, ref.fullRef])
        } catch {
            note("cannot fetch \(refLabel) from \(remote) (\(error)), so no baseline")
            return ([], Self.unavailableNotice)
        }
        let folders: [String]
        do {
            folders = try git.run([
                "ls-tree", "-d", "--name-only", "--full-tree", "FETCH_HEAD", Self.runsFolder + "/",
            ])
            .split(separator: "\n").map(String.init)
        } catch {
            note("cannot list \(Self.runsFolder)/ on \(refLabel) (\(error)), so no baseline")
            return ([], Self.unavailableNotice)
        }
        if folders.isEmpty {
            note("\(refLabel) has no runs under \(Self.runsFolder)/, so no baseline")
            return ([], nil)
        }
        let runs: [RunTotals] = folders.compactMap { folder in
            let path = "\(folder)/\(RunTotals.fileName)"
            do {
                return try RunTotals(json: Data(git.run(["show", "FETCH_HEAD:\(path)"]).utf8))
            } catch let error as RunTotalsError {
                note("skipped \(path) on \(refLabel): \(error)")
            } catch {
                note("skipped \(path) on \(refLabel): missing or not a Covane totals.json")
            }
            return nil
        }
        if runs.isEmpty {
            return ([], Self.unreadableRunsNotice)
        }
        if RunTotals.baseline(among: runs) == nil {
            note("\(refLabel) has no run with coverage, so no baseline")
        }
        return (runs, nil)
    }

    /// The runs that could be read; empty when the branch can't be fetched.
    func runs() -> [RunTotals] {
        loadRuns().runs
    }
}
