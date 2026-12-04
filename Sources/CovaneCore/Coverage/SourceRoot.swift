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
        folder == "/" ? "/" : (folder.hasSuffix("/") ? folder : folder + "/")
    }

    func overlaps(_ other: SourceRoot) -> Bool {
        let first = folderPrefix
        let second = other.folderPrefix
        return first.hasPrefix(second) || second.hasPrefix(first)
    }

    func relativePath(for filePath: String) -> String? {
        let prefix = folderPrefix
        guard filePath.hasPrefix(prefix) else { return nil }
        let remainder = String(filePath.dropFirst(prefix.count))
        if let label {
            return "\(label)/\(remainder)"
        }
        return remainder
    }
}
