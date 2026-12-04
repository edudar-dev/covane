import Foundation

struct ProgramError: Error, CustomStringConvertible {
    let program: String
    let message: String
    var description: String { "\(program) failed: \(message)" }
}

/// Runs a program found on `PATH` in the current folder and returns what it wrote.
/// - Throws: `ProgramError`, calling it `name`, with its own message if it fails.
func runProgram(_ arguments: [String], name: String) throws -> (output: Data, errors: Data) {
    // Standard error goes to a file: with two pipes read one after the other, a program
    // that fills the unread one never exits.
    let errorFile = FileManager.default.temporaryDirectory
        .appendingPathComponent("covane-\(UUID().uuidString).stderr")
    try Data().write(to: errorFile)
    defer { try? FileManager.default.removeItem(at: errorFile) }
    let errors = try FileHandle(forWritingTo: errorFile)
    let output = Pipe()
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = arguments
    process.standardOutput = output
    process.standardError = errors
    do {
        try process.run()
    } catch {
        throw ProgramError(program: name, message: error.localizedDescription)
    }
    let standardOutput = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    try errors.close()
    let standardError = try Data(contentsOf: errorFile)
    guard process.terminationStatus == 0 else {
        let text = String(decoding: standardError, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        throw ProgramError(
            program: name,
            message: text.isEmpty ? "it exited with status \(process.terminationStatus)." : text)
    }
    return (standardOutput, standardError)
}
