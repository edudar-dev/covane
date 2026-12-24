/// What `covane colors` was asked to do: it takes the branding options and nothing else.
public struct ColorsOptions: Sendable, Equatable {
    public static let commandWord = "colors"

    public static let usage = """
        usage: covane colors
        \(ReportAppearance.usage)
        Prints on stdout a block for .covane.json that keeps a report's colours, and on
        stderr its colour warnings, taking every series as recorded.
        """

    /// - Throws: `ReportOptionsError` for any argument left once the branding is read.
    public init(arguments: [String]) throws {
        _ = try OptionValues(arguments: arguments, allowed: [])
    }
}
