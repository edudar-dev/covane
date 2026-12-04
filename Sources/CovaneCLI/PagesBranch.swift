import CovaneCore
import Foundation

/// The runs published on a branch of the repository the command runs in (DESIGN.md D6,
/// D9), read with `git` from the branch's `origin` copy. Anything that stops a run from
/// being read is reported on stderr as a note and the run is left out.
struct PagesBranch {
    private static let runsFolder = PublishedLayout.runsFolder

    let name: String
    private let note: (String) -> Void
    private let git = Git()

    init(name: String, note: @escaping (String) -> Void) {
        self.name = name
        self.note = note
    }

    /// The runs that could be read; empty when the branch can't be fetched.
    func runs() -> [RunTotals] {
        do {
            try git.run(["fetch", "--quiet", "origin", "refs/heads/\(name)"])
        } catch {
            note("cannot fetch branch \(name) from origin (\(error)), so no baseline")
            return []
        }
        let folders: [String]
        do {
            folders = try git.run([
                "ls-tree", "-d", "--name-only", "--full-tree", "FETCH_HEAD", Self.runsFolder + "/",
            ])
            .split(separator: "\n").map(String.init)
        } catch {
            note("cannot list \(Self.runsFolder)/ on branch \(name) (\(error)), so no baseline")
            return []
        }
        if folders.isEmpty {
            note("branch \(name) has no runs under \(Self.runsFolder)/, so no baseline")
        }
        return folders.compactMap { folder in
            let path = "\(folder)/\(RunTotals.fileName)"
            do {
                return try RunTotals(json: Data(git.run(["show", "FETCH_HEAD:\(path)"]).utf8))
            } catch let error as RunTotalsError {
                note("skipped \(path) on branch \(name): \(error)")
            } catch {
                note("skipped \(path) on branch \(name): missing or not a Covane totals.json")
            }
            return nil
        }
    }
}
