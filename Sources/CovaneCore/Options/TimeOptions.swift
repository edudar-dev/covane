/// Options for measuring one test command and writing its elapsed interval.
public struct TimeOptions: Sendable, Equatable {
    public static let commandWord = "time"
    public static let usage = """
        usage: covane time --output <file.json> [--group <label>] -- <command> [args...]
        """

    public let outputPath: String
    public let groupLabel: String?
    public let command: [String]

    /// Throws for unknown options, missing values, missing output, or a missing command.
    public init(arguments: [String]) throws {
        var optionArguments: [String] = []
        var commandArguments: [String] = []
        var index = arguments.startIndex
        while index < arguments.endIndex {
            if arguments[index] == "--" {
                commandArguments = Array(arguments[(index + 1)...])
                break
            }
            optionArguments.append(arguments[index])
            if index + 1 < arguments.endIndex {
                optionArguments.append(arguments[index + 1])
                index += 2
            } else {
                index += 1
            }
        }
        let values = try OptionValues(
            arguments: optionArguments, allowed: ["--output", "--group"])
        outputPath = try values.required("--output")
        groupLabel = values["--group"]
        guard !commandArguments.isEmpty else { throw ReportOptionsError.missingCommand }
        command = commandArguments
    }
}
