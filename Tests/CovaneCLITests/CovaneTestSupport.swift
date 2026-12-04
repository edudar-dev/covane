import Foundation

private final class BundleAnchor {}

func findCovaneExecutable() -> URL? {
    let maxAncestorDepth = 5
    var directory = Bundle(for: BundleAnchor.self).bundleURL.deletingLastPathComponent()
    for _ in 0..<maxAncestorDepth {
        let candidate = directory.appendingPathComponent("covane")
        if FileManager.default.isExecutableFile(atPath: candidate.path) {
            return candidate
        }
        directory = directory.deletingLastPathComponent()
    }
    return nil
}
