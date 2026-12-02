/// What `covane history` was asked to do, read from the arguments after the command word.
public struct HistoryOptions: Sendable, Equatable {
    public static let commandWord = "history"

    public static let usage = """
        usage: covane history --runs <folder of <commit>/totals.json> --output <page.html>
                              [--title <text>]
        """

    /// The folder whose subfolders are one run each (DESIGN.md D7).
    public let runsFolder: String
    /// The page to write; `report.css` goes beside it.
    public let outputPath: String
    public let title: String

    /// - Throws: `ReportOptionsError` for an unknown option, an option without its value
    ///   or a missing required option.
    public init(arguments: [String]) throws {
        var values: [String: String] = [:]
        var index = arguments.startIndex
        while index < arguments.endIndex {
            let option = arguments[index]
            guard Self.options.contains(option) else {
                throw ReportOptionsError.unknownOption(option)
            }
            guard index + 1 < arguments.endIndex else {
                throw ReportOptionsError.missingValue(option: option)
            }
            values[option] = arguments[index + 1]
            index += 2
        }
        func required(_ option: String) throws -> String {
            guard let value = values[option] else { throw ReportOptionsError.missingOption(option) }
            return value
        }
        runsFolder = try required("--runs")
        outputPath = try required("--output")
        title = values["--title"] ?? ReportOptions.defaultTitle
    }

    private static let options: Set = ["--runs", "--output", "--title"]
}
