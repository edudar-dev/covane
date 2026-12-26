/// What `covane unavailable` was asked to do, read from the arguments after the command
/// word.
public struct UnavailableOptions: Sendable, Equatable {
    public static let commandWord = "unavailable"

    public static let usage = """
        usage: covane unavailable --output <site folder> --reason <text>
                                  [--title <text>] [--commit <sha>] [--subject <text>]
                                  [--run-url <https-url>] [--junit <[label=]file|folder>]...
                                  [--test-timing <file.json>]...
        \(ReportAppearance.usage)
        """

    /// The folder to write the run's files to, as `--output` of a normal run.
    public let outputFolder: String
    /// Why the run has no coverage, such as "Package tests failed". Untrusted text.
    public let reason: String
    public let title: String
    public let commit: String?
    public let runURL: String?
    public let junitInputs: [JUnitInput]
    /// Runner-measured elapsed interval files in JSON; empty when none were supplied.
    public let testTimingPaths: [String]
    public let subject: String?

    /// - Throws: `ReportOptionsError` for an unknown option, an option without its value
    ///   or a missing required option.
    public init(arguments: [String]) throws {
        let values = try OptionValues(arguments: arguments, allowed: Self.options)
        outputFolder = try values.required("--output")
        reason = try values.required("--reason")
        title = values["--title"] ?? ReportOptions.defaultTitle
        commit = values["--commit"]
        subject = values["--subject"]
        runURL = try values.runURL()
        testTimingPaths = values.all("--test-timing")
        junitInputs = try values.all("--junit").map(JUnitInput.init)
    }

    private static let options: Set = [
        "--test-timing",
        "--output", "--reason", "--title", "--commit", "--subject", "--run-url", "--junit",
    ]
}
