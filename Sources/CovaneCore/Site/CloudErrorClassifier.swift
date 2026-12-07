import Foundation

/// Classifies stderr or transport error text from cloud storage CLIs to decide whether
/// a failed upload or baseline fetch is worth retrying.
public enum CloudErrorClassifier: Sendable {
    private static let transientPhrases = [
        "timed out", "timeout", "timedout",
        "too many requests", "slowdown", "throttling",
        "internalerror", "serviceunavailable", "serverbusy",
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
        let regex: NSRegularExpression
        do {
            regex = try NSRegularExpression(
                pattern: #"(?<![/\-.\w])(?:429|500|502|503|504|eof)(?![/\-.\w])"#,
                options: .caseInsensitive)
        } catch {
            preconditionFailure("Invalid regex pattern: \(error)")
        }
        let range = NSRange(message.startIndex..<message.endIndex, in: message)
        return regex.firstMatch(in: message, range: range) != nil
    }
}
