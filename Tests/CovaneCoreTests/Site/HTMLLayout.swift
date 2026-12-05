import Foundation

extension String {
    // Only for structural assertions; source, failure output and renderer tests use exact text.
    var withCompactHTMLLayout: String {
        replacingOccurrences(of: #">\s*\n\s*<"#, with: "><", options: .regularExpression)
            .replacingOccurrences(
                of: #"\s*\n\s*(?=[a-z-]+=|>)"#, with: " ", options: .regularExpression)
    }
}
