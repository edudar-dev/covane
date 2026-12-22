/// One sources folder, optionally assigning all of its files to a module label.
public struct SourceRoot: Sendable, Equatable {
    public let label: String?
    public let folder: String

    public init(label: String? = nil, folder: String) {
        self.label = label
        self.folder = folder
    }

    /// Parses `[label=]<folder>`.
    ///
    /// - Throws: `ReportOptionsError.invalidSourceRoot` for an empty label or folder.
    public init(_ value: String) throws {
        let parts = value.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
        guard let folder = parts.last, !folder.isEmpty,
            parts.count == 1 || !parts[0].isEmpty
        else { throw ReportOptionsError.invalidSourceRoot(value) }
        label = parts.count == 2 ? String(parts[0]) : nil
        self.folder = String(folder)
    }

    private var folderPrefix: String {
        let normalized = Self.normalizedPath(folder)
        return normalized == "/" ? "/" : (normalized.hasSuffix("/") ? normalized : normalized + "/")
    }

    func overlaps(_ other: SourceRoot) -> Bool {
        let first = folderPrefix
        let second = other.folderPrefix
        return first.hasPrefix(second) || second.hasPrefix(first)
    }

    func relativePath(for filePath: String) -> String? {
        let normalizedFile = Self.normalizedPath(filePath)
        let prefix = folderPrefix
        guard normalizedFile.hasPrefix(prefix) else { return nil }
        let remainder = String(normalizedFile.dropFirst(prefix.count))
        if let label {
            return "\(label)/\(remainder)"
        }
        return remainder
    }

    private static func normalizedPath(_ path: String) -> String {
        let slashed = withoutPrivateAlias(path.replacingOccurrences(of: "\\", with: "/"))
        let chars = Array(slashed)
        guard chars.count >= 3, chars[0].isASCII, chars[0].isLetter,
            chars[1] == ":", chars[2] == "/"
        else { return slashed }
        return String(chars[0]).lowercased() + String(chars.dropFirst())
    }

    /// macOS links `/tmp`, `/var` and `/etc` into `/private`. The compiler records one
    /// spelling and Foundation shortens the sources folder to the other, so both compare
    /// as the short one. Elsewhere the two are different folders.
    private static func withoutPrivateAlias(_ path: String) -> String {
        #if os(macOS)
            let privatePrefix = "/private"
            for folder in ["/tmp", "/var", "/etc"] {
                let aliased = privatePrefix + folder
                if path == aliased || path.hasPrefix(aliased + "/") {
                    return String(path.dropFirst(privatePrefix.count))
                }
            }
        #endif
        return path
    }
}
