import Foundation

/// Classifies stderr or transport error text from cloud storage CLIs to decide whether
/// a failed upload or baseline fetch is worth retrying.
public enum CloudErrorClassifier: Sendable {
    private static let transientPhrases = [
        "timed out", "timeout", "etimedout",
        "too many requests", "slowdown", "throttling",
        "internalerror", "serviceunavailable",
        "connection reset", "econnreset", "broken pipe",
        "temporary failure in name resolution", "could not resolve host", "eai_again",
    ]

    /// Returns `true` when `message` indicates a transient network, timeout, throttling,
    /// or 5xx server failure rather than a permanent auth, missing-CLI, or not-found error.
    public static func isTransient(_ message: String) -> Bool {
        let lowered = message.lowercased()
        if transientPhrases.contains(where: { lowered.contains($0) }) {
            return true
        }
        guard
            let regex = try? NSRegularExpression(
                pattern: #"\b(?:429|500|502|503|504|eof)\b"#, options: .caseInsensitive)
        else {
            return false
        }
        let range = NSRange(message.startIndex..<message.endIndex, in: message)
        return regex.firstMatch(in: message, range: range) != nil
    }
}
