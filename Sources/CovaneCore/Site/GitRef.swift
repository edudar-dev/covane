import Foundation

/// A validated Git reference name, resolving bare branch names to `refs/heads/<name>`.
public struct GitRef: Sendable, Equatable {
    /// The full Git ref name (for example `refs/heads/covane-data` or `refs/covane/pages`).
    public let fullRef: String

    /// The branch name when `fullRef` is under `refs/heads/`, otherwise `nil`.
    public var branchName: String? {
        fullRef.hasPrefix("refs/heads/") ? String(fullRef.dropFirst("refs/heads/".count)) : nil
    }

    /// Resolves and validates a bare branch name or full `refs/...` reference.
    /// - Throws: `GitRefError` when the ref is empty or violates Git ref hygiene rules.
    public init(_ raw: String) throws {
        if raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw GitRefError.empty
        }
        guard Self.isValidRef(raw) else {
            throw GitRefError.invalid(raw)
        }
        if raw.hasPrefix("refs/") {
            let remainder = raw.dropFirst("refs/".count)
            guard !remainder.isEmpty else {
                throw GitRefError.invalid(raw)
            }
            self.fullRef = raw
        } else {
            self.fullRef = "refs/heads/\(raw)"
        }
    }

    private static let forbiddenSubstrings = ["//", "..", "@{"]
    private static let forbiddenCharacters = CharacterSet(charactersIn: " ~^:?*[\\")

    private static func isValidRef(_ raw: String) -> Bool {
        guard !raw.hasPrefix("/"), !raw.hasSuffix("/") else { return false }
        guard
            !raw.contains(where: {
                $0.isWhitespace || ($0.isASCII && ($0.asciiValue ?? 0) < 0x20)
                    || $0.asciiValue == 0x7F
            })
        else {
            return false
        }
        guard !forbiddenSubstrings.contains(where: { raw.contains($0) }) else { return false }
        guard raw.rangeOfCharacter(from: forbiddenCharacters) == nil else { return false }
        let components = raw.split(separator: "/", omittingEmptySubsequences: false)
        return components.allSatisfy {
            !$0.isEmpty && !$0.hasPrefix(".") && !$0.hasSuffix(".") && !$0.hasSuffix(".lock")
        }
    }
}

/// Errors raised when validating a `GitRef`.
public enum GitRefError: Error, Sendable, Equatable, CustomStringConvertible {
    case empty
    case invalid(String)

    public var description: String {
        switch self {
        case .empty:
            "Git ref must not be empty."
        case .invalid(let raw):
            "\"\(raw)\" is not a valid Git ref."
        }
    }
}
