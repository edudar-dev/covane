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

/// A resolved `Process` launch configuration, including any environment overrides needed
/// to pass arguments safely through `cmd.exe` on Windows.
struct ProcessInvocation: Equatable {
    let executableURL: URL
    let arguments: [String]
    let extraEnvironment: [String: String]
}

/// Quotes an argument for a single `cmd.exe` command line using standard Windows
/// double-quoting when it is empty or contains whitespace, quotes, or `cmd.exe`
/// metacharacters.
/// - Throws: `CommandError` if `argument` contains `\r`, `\n`, or `\0`.
func quoteCmdArgument(_ argument: String) throws -> String {
    if argument.contains(where: { $0 == "\r" || $0 == "\n" || $0 == "\0" }) {
        throw CommandError(message: "Command argument cannot contain newline or NUL characters.")
    }
    guard !argument.isEmpty else { return "\"\"" }
    let cmdMetacharacters: Set<Character> = [
        " ", "\t", "\"", "&", "|", "<", ">", "^", "(", ")", "%", "!", ";", ",", "=",
    ]
    guard argument.contains(where: { cmdMetacharacters.contains($0) }) else {
        return argument
    }
    var quoted = "\""
    var pendingBackslashes = 0
    for character in argument {
        if character == "\\" {
            pendingBackslashes += 1
        } else if character == "\"" {
            quoted.append(String(repeating: "\\", count: pendingBackslashes * 2 + 1))
            quoted.append("\"")
            pendingBackslashes = 0
        } else {
            if pendingBackslashes > 0 {
                quoted.append(String(repeating: "\\", count: pendingBackslashes))
                pendingBackslashes = 0
            }
            quoted.append(character)
        }
    }
    if pendingBackslashes > 0 {
        quoted.append(String(repeating: "\\", count: pendingBackslashes * 2))
    }
    quoted.append("\"")
    return quoted
}

/// Builds the `ProcessInvocation` for `Process`, wrapping `.cmd`/`.bat` executables in
/// `cmd.exe /d /c %_COVANE_CMD%` so `cmd.exe` expands and parses the quoted command line
/// once without `call` double-parsing.
func processInvocation(
    for resolvedExecutable: URL,
    arguments: [String],
    comspec: String? = environmentValue(named: "COMSPEC"),
    cmdExecutable: URL? = nil
) throws -> ProcessInvocation {
    guard isWindowsBatchFile(resolvedExecutable) else {
        return ProcessInvocation(
            executableURL: resolvedExecutable,
            arguments: arguments,
            extraEnvironment: [:]
        )
    }
    let shellURL =
        cmdExecutable
        ?? comspec.flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        ?? URL(fileURLWithPath: #"C:\Windows\System32\cmd.exe"#)
    let quotedCommand = try ([resolvedExecutable.path] + arguments)
        .map(quoteCmdArgument)
        .joined(separator: " ")
    return ProcessInvocation(
        executableURL: shellURL,
        arguments: ["/d", "/c", "%_COVANE_CMD%"],
        extraEnvironment: ["_COVANE_CMD": quotedCommand]
    )
}

/// Configures `process` with the executable and arguments of `command`, preserving any
/// existing `process.environment`.
func configureProcess(_ process: Process, command: [String]) throws {
    let executable = command[0]
    let resolved = resolveExecutable(executable) ?? URL(fileURLWithPath: executable)
    #if os(Windows)
        let invocation = try processInvocation(
            for: resolved, arguments: Array(command.dropFirst()))
        process.executableURL = invocation.executableURL
        process.arguments = invocation.arguments
        if !invocation.extraEnvironment.isEmpty {
            var environment = process.environment ?? ProcessInfo.processInfo.environment
            for (key, value) in invocation.extraEnvironment {
                environment[key] = value
            }
            process.environment = environment
        }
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
    do {
        try configureProcess(process, command: arguments)
        process.standardOutput = output
        process.standardError = errors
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
