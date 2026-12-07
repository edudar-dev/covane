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
func resolveExecutable(_ nameOrPath: String) -> URL? {
    #if os(Windows)
        return resolveWindowsExecutable(nameOrPath)
    #else
        return resolvePOSIXExecutable(nameOrPath)
    #endif
}

func resolvePOSIXExecutable(
    _ nameOrPath: String,
    pathEnvironment: String? = environmentValue(named: "PATH")
) -> URL? {
    if nameOrPath.contains("/") {
        return URL(fileURLWithPath: nameOrPath)
    }
    for folder in pathDirectoryURLs(in: pathEnvironment, separator: ":") {
        let candidate = folder.appendingPathComponent(nameOrPath)
        var isDirectory: ObjCBool = false
        if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory),
            !isDirectory.boolValue,
            FileManager.default.isExecutableFile(atPath: candidate.path)
        {
            return candidate
        }
    }
    return nil
}

func resolveWindowsExecutable(
    _ nameOrPath: String,
    pathEnvironment: String? = environmentValue(named: "PATH"),
    pathExtensions: String? = environmentValue(named: "PATHEXT")
) -> URL? {
    if nameOrPath.contains("/") || nameOrPath.contains("\\") {
        return URL(fileURLWithPath: nameOrPath)
    }
    let rawExtensions = (pathExtensions ?? ".EXE;.CMD;.BAT;.COM")
        .split(separator: ";")
        .map { String($0).lowercased() }
        .filter { !$0.isEmpty }
    let existingExtension = URL(fileURLWithPath: nameOrPath).pathExtension.lowercased()
    let hasKnownExtension =
        !existingExtension.isEmpty && rawExtensions.contains(".\(existingExtension)")
    let extensions = hasKnownExtension ? [""] : rawExtensions + [""]

    for folder in pathDirectoryURLs(in: pathEnvironment, separator: ";") {
        for ext in extensions {
            let candidate = folder.appendingPathComponent(nameOrPath + ext)
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDirectory),
                !isDirectory.boolValue
            {
                return candidate
            }
        }
    }
    return nil
}

private func pathDirectoryURLs(in pathEnvironment: String?, separator: Character) -> [URL] {
    guard let pathEnvironment, !pathEnvironment.isEmpty else { return [] }
    return pathEnvironment.split(separator: separator).compactMap { rawDirectory in
        let directory = String(rawDirectory)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\""))
        return directory.isEmpty ? nil : URL(fileURLWithPath: directory)
    }
}

private func environmentValue(named name: String) -> String? {
    let environment = ProcessInfo.processInfo.environment
    if let exact = environment[name] { return exact }
    let target = name.lowercased()
    return environment.first { $0.key.lowercased() == target }?.value
}

/// Returns `true` when `url` is a Windows batch wrapper (`.cmd` or `.bat`, case-insensitive).
func isWindowsBatchFile(_ url: URL) -> Bool {
    let ext = url.pathExtension.lowercased()
    return ext == "cmd" || ext == "bat"
}

/// Escapes `cmd.exe` metacharacters for arguments that `Process` passes unquoted.
func escapeCmdArgument(_ argument: String) -> String {
    guard !argument.isEmpty else { return argument }
    if argument.contains(where: { $0 == " " || $0 == "\t" || $0 == "\"" }) {
        return argument
    }
    var escaped = ""
    escaped.reserveCapacity(argument.count)
    for character in argument {
        switch character {
        case "&", "|", "<", ">", "(", ")", "^":
            escaped.append("^")
            escaped.append(character)
        default:
            escaped.append(character)
        }
    }
    return escaped
}

/// Builds the `(executableURL, arguments)` pair for `Process`, wrapping `.cmd`/`.bat`
/// executables in `cmd.exe /d /c call ...` so they run reliably on Windows.
func processInvocation(
    for resolvedExecutable: URL,
    arguments: [String],
    comspec: String? = environmentValue(named: "COMSPEC"),
    cmdExecutable: URL? = nil
) -> (executableURL: URL, arguments: [String]) {
    guard isWindowsBatchFile(resolvedExecutable) else {
        return (resolvedExecutable, arguments)
    }
    let shellURL =
        cmdExecutable
        ?? comspec.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        ?? URL(fileURLWithPath: #"C:\Windows\System32\cmd.exe"#)
    let escapedArgs = arguments.map(escapeCmdArgument)
    return (shellURL, ["/d", "/c", "call", resolvedExecutable.path] + escapedArgs)
}

/// Configures `process` with the executable and arguments of `command`.
func configureProcess(_ process: Process, command: [String]) {
    let executable = command[0]
    let resolved = resolveExecutable(executable) ?? URL(fileURLWithPath: executable)
    #if os(Windows)
        let invocation = processInvocation(for: resolved, arguments: Array(command.dropFirst()))
        process.executableURL = invocation.executableURL
        process.arguments = invocation.arguments
    #else
        process.executableURL = resolved
        process.arguments = Array(command.dropFirst())
    #endif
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
