import Foundation

/// Scrubs credentials, tokens, and cloud keys from diagnostic messages before they reach
/// stderr, CI logs, or rendered notices.
public enum SecretRedactor: Sendable {
    /// Returns `text` with known credential patterns replaced by `***`.
    public static func redact(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var result = text
        result = replacing(
            #"([a-zA-Z][a-zA-Z0-9+.-]*://)([^/\s:]*):([^/\s@]*)@"#,
            in: result, with: "$1***:***@")
        result = replacing(#"([a-zA-Z][a-zA-Z0-9+.-]*://)([^/\s:@]+)@"#, in: result, with: "$1***@")
        result = replacing(
            #"([?&](?:sig|X-Amz-Signature|X-Amz-Security-Token|X-Amz-Credential|token|key|access_token)=)[^&\s"'#]+"#,
            options: .caseInsensitive, in: result, with: "$1***")
        result = replacing(
            #"(\bAuthorization:\s*)[^\r\n]+"#,
            options: .caseInsensitive, in: result, with: "$1***")
        result = replacing(
            #"(\b(?:AccountKey|SharedAccessSignature)=)(?:"[^"]*"|'[^']*'|[^;\s"']+)"#,
            options: .caseInsensitive, in: result, with: "$1***")
        result = replacing(#"\b(?:AKIA|ASIA)[A-Z0-9]{16}\b"#, in: result, with: "***")
        return result
    }

    private static func replacing(
        _ pattern: String, options: NSRegularExpression.Options = [], in text: String,
        with template: String
    ) -> String {
        let regex: NSRegularExpression
        do {
            regex = try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            preconditionFailure("Invalid regex pattern: \(error)")
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }
}
