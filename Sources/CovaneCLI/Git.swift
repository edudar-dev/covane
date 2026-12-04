import Foundation

/// Runs `git` in one folder: the current one, or the folder given.
struct Git {
    private let directory: URL?

    init(directory: URL? = nil) {
        self.directory = directory
    }

    /// Runs `git` and returns its standard output.
    /// - Throws: `GitError` with git's own message when it can't start or exits non-zero.
    @discardableResult
    func run(_ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git"] + arguments
        process.currentDirectoryURL = directory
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

struct GitError: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}
