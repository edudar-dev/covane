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
