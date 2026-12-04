/// What `covane record` was asked to do, read from the arguments after the command word.
public struct RecordOptions: Sendable, Equatable {
    public static let commandWord = "record"

    public static let usage = """
        usage: covane record --output <file.xml> --suite <name> --name <case>
                             [--classname <name>] -- <command> [args...]
        """

    /// Where to write the JUnit XML file.
    public let outputPath: String
    /// The `<testsuite>` name.
    public let suite: String
    /// The `<testcase>` name.
    public let name: String
    /// Optional `<testcase classname="...">` override.
    public let classname: String?
    /// Non-empty command and arguments after `--`.
    public let command: [String]

    /// - Throws: `ReportOptionsError` for an unknown option, an option without its value,
    ///   a missing required option, or a missing `-- <command> [args...]`.
    public init(arguments: [String]) throws {
        var optionArguments: [String] = []
        var commandArguments: [String] = []
        var index = arguments.startIndex
        while index < arguments.endIndex {
            let argument = arguments[index]
            if argument == "--" {
                commandArguments = Array(arguments[(index + 1)...])
                break
            }
            optionArguments.append(argument)
            if index + 1 < arguments.endIndex {
                optionArguments.append(arguments[index + 1])
                index += 2
            } else {
                index += 1
            }
        }

        let values = try OptionValues(arguments: optionArguments, allowed: Self.options)
        outputPath = try values.required("--output")
        suite = try values.required("--suite")
        name = try values.required("--name")
        classname = values["--classname"]
        guard !commandArguments.isEmpty else {
            throw ReportOptionsError.missingCommand
        }
        command = commandArguments
    }

    private static let options: Set = ["--output", "--suite", "--name", "--classname"]
}
