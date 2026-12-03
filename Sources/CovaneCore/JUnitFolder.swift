import Foundation

/// What the command found at a `--junit` path.
public enum JUnitPath: Sendable, Equatable {
    case file
    /// The names of the files directly in the folder, in any order.
    case folder(fileNames: [String])
    case nothing
}

public enum JUnitFolderError: Error, Equatable {
    case missing(path: String)
    case noXMLFiles(path: String)
}

extension JUnitFolderError: CustomStringConvertible {
    public var description: String {
        switch self {
        case .missing(let path): "There is no JUnit folder at \(path)."
        case .noXMLFiles(let path): "There is no .xml file in the JUnit folder \(path)."
        }
    }
}

extension JUnitInput {
    /// The files to read for this input, each under its label: a folder's `.xml` files in
    /// name order, otherwise the path itself. A missing `.xml` path counts as a file, so
    /// that reading it fails.
    /// - Throws: `JUnitFolderError` for a folder without `.xml` files, or nothing at a path
    ///   that doesn't name an `.xml` file.
    public func files(at found: JUnitPath) throws -> [JUnitInput] {
        switch found {
        case .file:
            return [self]
        case .nothing:
            guard path.hasSuffix(Self.fileSuffix) else {
                throw JUnitFolderError.missing(path: path)
            }
            return [self]
        case .folder(let fileNames):
            let names = fileNames.filter { $0.hasSuffix(Self.fileSuffix) }.sorted()
            guard !names.isEmpty else { throw JUnitFolderError.noXMLFiles(path: path) }
            return names.map {
                JUnitInput(label: label, path: (path as NSString).appendingPathComponent($0))
            }
        }
    }

    private static let fileSuffix = ".xml"
}
