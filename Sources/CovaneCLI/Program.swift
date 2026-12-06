import Foundation

#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#elseif canImport(Musl)
    import Musl
#elseif canImport(ucrt)
    import ucrt
#endif

func exitProcess(_ status: Int32) -> Never {
    exit(status)
}

/// Resolves `nameOrPath` to an executable URL using `PATH` (and `PATHEXT` on Windows)
/// when `nameOrPath` is a bare command name.
func resolveExecutable(
    _ nameOrPath: String,
    pathEnvironment: String? = environmentValue(named: "PATH"),
    pathExtensions: String? = environmentValue(named: "PATHEXT"),
    isWindows: Bool = {
        #if os(Windows)
            true
        #else
            false
        #endif
    }()
) -> URL? {
    if nameOrPath.contains("/") || (isWindows && nameOrPath.contains("\\")) {
        return URL(fileURLWithPath: nameOrPath)
    }
    guard let pathEnvironment, !pathEnvironment.isEmpty else { return nil }
    let separator: Character = isWindows ? ";" : ":"
    let extensions: [String]
    if isWindows && URL(fileURLWithPath: nameOrPath).pathExtension.isEmpty {
        let rawExtensions = (pathExtensions ?? ".EXE;.CMD;.BAT;.COM")
            .split(separator: ";")
            .map { String($0).lowercased() }
            .filter { !$0.isEmpty }
        extensions = [""] + rawExtensions
    } else {
        extensions = [""]
    }
    for rawDirectory in pathEnvironment.split(separator: separator) where !rawDirectory.isEmpty {
        let directory = String(rawDirectory)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        guard !directory.isEmpty else { continue }
        let folder = URL(fileURLWithPath: directory)
        for ext in extensions {
            let candidate = folder.appendingPathComponent(nameOrPath + ext)
            if isWindows {
                var isDirectory: ObjCBool = false
                if FileManager.default.fileExists(
                    atPath: candidate.path, isDirectory: &isDirectory),
                    !isDirectory.boolValue
                {
                    return candidate
                }
            } else if FileManager.default.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }
    }
    return nil
}

private func environmentValue(named name: String) -> String? {
    let environment = ProcessInfo.processInfo.environment
    if let exact = environment[name] { return exact }
    let target = name.lowercased()
    return environment.first { $0.key.lowercased() == target }?.value
}

/// Configures `process` with the executable and arguments of `command`.
func configureProcess(_ process: Process, command: [String]) {
    let executable = command[0]
    process.executableURL = resolveExecutable(executable) ?? URL(fileURLWithPath: executable)
    process.arguments = Array(command.dropFirst())
}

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
    configureProcess(process, command: arguments)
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
