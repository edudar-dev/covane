/// What `covane history` was asked to do, read from the arguments after the command word.
public struct HistoryOptions: Sendable, Equatable {
    public static let commandWord = "history"

    public static let usage = """
        usage: covane history --runs <folder of <commit>/totals.json> --output <page.html>
                              [--title <text>]
        \(ReportAppearance.usage)
        """

    /// The folder whose subfolders are one run each (DECISIONS.md D7).
    public let runsFolder: String
    /// The page to write; `report.css` goes beside it.
    public let outputPath: String
    public let title: String

    /// - Throws: `ReportOptionsError` for an unknown option, an option without its value
    ///   or a missing required option.
    public init(arguments: [String]) throws {
        let values = try OptionValues(arguments: arguments, allowed: Self.options)
        runsFolder = try values.required("--runs")
        outputPath = try values.required("--output")
        title = values["--title"] ?? ReportOptions.defaultTitle
    }

    private static let options: Set = ["--runs", "--output", "--title"]
}
