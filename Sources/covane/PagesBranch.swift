import CovaneCore
import Foundation

/// The runs published on a branch of the repository the command runs in (DESIGN.md D6,
/// D9), read with `git` from the branch's `origin` copy. Anything that stops a run from
/// being read is reported on stderr as a note and the run is left out.
struct PagesBranch {
    /// Where the branch keeps one folder per run, each with its `totals.json`.
    private static let runsFolder = "tests"

    let name: String
    private let note: (String) -> Void

    init(name: String, note: @escaping (String) -> Void) {
        self.name = name
        self.note = note
    }

    /// The runs that could be read; empty when the branch can't be fetched.
    func runs() -> [RunTotals] {
        do {
            try git(["fetch", "--quiet", "origin", "refs/heads/\(name)"])
        } catch {
            note("cannot fetch branch \(name) from origin (\(error)), so no baseline")
            return []
        }
        let folders: [String]
        do {
            folders = try git(["ls-tree", "-d", "--name-only", "FETCH_HEAD", Self.runsFolder + "/"])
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
                return try RunTotals(json: Data(git(["show", "FETCH_HEAD:\(path)"]).utf8))
            } catch let error as RunTotalsError {
                note("skipped \(path) on branch \(name): \(error)")
            } catch {
                note("skipped \(path) on branch \(name): missing or not a Covane totals.json")
            }
            return nil
        }
    }

    /// Runs `git` in the current folder and returns its output.
    /// - Throws: `GitError` with git's own message when it can't start or exits non-zero.
    private func git(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git"] + arguments
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        do {
            try process.run()
        } catch {
            throw GitError(message: "cannot run git: \(error.localizedDescription)")
        }
        let data = output.fileHandleForReading.readDataToEndOfFile()
        let errorData = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            let text = String(decoding: errorData, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            throw GitError(
                message: text.isEmpty ? "git exited with \(process.terminationStatus)" : text)
        }
        return String(decoding: data, as: UTF8.self)
    }
}

private struct GitError: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}
