import Foundation

extension String {
    // Only for structural assertions; source, failure output and renderer tests use exact text.
    var withCompactHTMLLayout: String {
        replacingOccurrences(of: #">\s*\n\s*<"#, with: "><", options: .regularExpression)
            .replacingOccurrences(
                of: #"\s*\n\s*(?=[a-z-]+=|>)"#, with: " ", options: .regularExpression)
    }

    /// Tabs as plain links to their words, for tests about where the tabs go.
    var withPlainTabs: String {
        replacingOccurrences(
            of: #"<svg class="tab-icon".*?</svg><span class="tab-label">(.*?)</span>"#,
            with: "$1", options: .regularExpression)
    }
}
