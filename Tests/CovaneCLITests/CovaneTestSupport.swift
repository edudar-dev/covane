import Foundation

private final class BundleAnchor {}

func findCovaneExecutable() -> URL? {
    #if os(Windows)
        let executableName = "covane.exe"
    #else
        let executableName = "covane"
    #endif
    let maxAncestorDepth = 5
    let startingDirectories = [
        Bundle(for: BundleAnchor.self).bundleURL.deletingLastPathComponent(),
        URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent(),
    ]
    for start in startingDirectories {
        var directory = start
        for _ in 0..<maxAncestorDepth {
            for candidate in [
                directory.appendingPathComponent(executableName),
                directory.appendingPathComponent("release").appendingPathComponent(executableName),
            ] where isExecutableRegularFile(at: candidate.path) {
                return candidate
            }
            directory = directory.deletingLastPathComponent()
        }
    }
    return nil
}

private func isExecutableRegularFile(at path: String) -> Bool {
    var isDirectory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory),
        !isDirectory.boolValue
    else { return false }
    return FileManager.default.isExecutableFile(atPath: path)
}

func shellCommand(posix: String, windows: String) -> [String] {
    #if os(Windows)
        ["powershell", "-NoProfile", "-Command", windows]
    #else
        ["/bin/sh", "-c", posix]
    #endif
}

func writeStubExecutable(
    named name: String, in directory: URL, posix: String, windows: String
) throws {
    #if os(Windows)
        let url = directory.appendingPathComponent("\(name).cmd")
        try Data("@echo off\r\n\(windows)\r\n".utf8).write(to: url)
    #else
        let url = directory.appendingPathComponent(name)
        try Data("#!/bin/sh\n\(posix)\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
    #endif
}

func environmentWithPrependedPath(_ directory: URL) -> [String: String] {
    var environment = ProcessInfo.processInfo.environment
    #if os(Windows)
        let separator = ";"
        let pathKey = environment.keys.first { $0.lowercased() == "path" } ?? "PATH"
    #else
        let separator = ":"
        let pathKey = "PATH"
    #endif
    let existing = environment[pathKey] ?? ""
    environment[pathKey] =
        existing.isEmpty ? directory.path : "\(directory.path)\(separator)\(existing)"
    return environment
}
