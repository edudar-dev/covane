/// What `covane publish` was asked to do, read from the arguments after the command word.
public struct PublishOptions: Sendable, Equatable {
    public static let commandWord = "publish"

    public static let usage = """
        usage: covane publish --site <report folder>
                              [--pages-ref <name|ref> | --pages-branch <name|ref>]
                              [--output <folder|url>] [--remote <name>] [--title <text>]
                              [--commit <sha>] [--subject <text>]
                              [--run-url <https-url>] [--junit <[label=]file|folder>]...
                              [--test-timing <file.json>]
                              [--tests-outcome success|failure|skipped|cancelled]
                              [--report-outcome success|failure|skipped|cancelled]
                              [--runs-to-keep <n>]
        """

    public static let defaultRemote = "origin"

    /// The report folder to publish; unused, and so need not exist, when an outcome says
    /// the run has no coverage.
    public let siteFolder: String
    /// The Git ref to publish to; nil when publishing only to `outputDestination`.
    public let pagesRef: GitRef?
    /// A local folder or cloud object-storage destination to publish to; nil when
    /// publishing only to `pagesRef`.
    public let outputDestination: PublishDestination?
    /// The Git remote to push `pagesRef` to; defaults to `"origin"`.
    public let remote: String
    public let title: String
    /// Nil to take the repository's current commit.
    public let commit: String?
    /// Nil to take the current commit's subject.
    public let subject: String?
    public let runURL: String?
    public let junitInputs: [JUnitInput]
    /// Runner-measured elapsed intervals in JSON; nil when no timing file was supplied.
    public let testTimingPath: String?
    public let testsOutcome: ActionOutcome
    public let reportOutcome: ActionOutcome
    public let runsToKeep: Int

    /// - Throws: `ReportOptionsError`, `GitRefError`, or `PublishDestinationError` for an
    ///   unknown option, an option without its value, a missing or conflicting target, an
    ///   invalid ref or destination, an outcome that isn't one of the four, or a run count
    ///   that isn't a whole number of at least one.
    public init(arguments: [String]) throws {
        let values = try OptionValues(arguments: arguments, allowed: Self.options)
        siteFolder = try values.required("--site")
        let pagesBranch = values["--pages-branch"]
        let pagesRefValue = values["--pages-ref"]
        guard pagesBranch == nil || pagesRefValue == nil else {
            throw ReportOptionsError.pagesBranchWithPagesRef
        }
        pagesRef = try (pagesRefValue ?? pagesBranch).map(GitRef.init)
        outputDestination = try values["--output"].map(PublishDestination.init(parsing:))
        if values["--remote"] != nil, pagesRef == nil {
            throw ReportOptionsError.remoteWithoutPagesRef
        }
        guard pagesRef != nil || outputDestination != nil else {
            throw ReportOptionsError.missingPublishTarget
        }
        remote = values["--remote"] ?? Self.defaultRemote
        title = values["--title"] ?? ReportOptions.defaultTitle
        commit = values["--commit"]
        subject = values["--subject"]
        runURL = try values.runURL()
        testTimingPath = values["--test-timing"]
        junitInputs = try values.all("--junit").map(JUnitInput.init)
        testsOutcome = try Self.outcome(values, "--tests-outcome")
        reportOutcome = try Self.outcome(values, "--report-outcome")
        runsToKeep = try Self.runsToKeep(values)
    }

    private static let options: Set = [
        "--test-timing",
        "--run-url", "--junit", "--site", "--pages-branch", "--pages-ref", "--output", "--remote",
        "--title", "--commit", "--subject", "--tests-outcome", "--report-outcome",
        "--runs-to-keep",
    ]

    private static func outcome(_ values: OptionValues, _ option: String) throws -> ActionOutcome {
        guard let value = values[option] else { return .success }
        guard let outcome = ActionOutcome(rawValue: value) else {
            throw ReportOptionsError.notAnOutcome(option: option, value: value)
        }
        return outcome
    }

    private static func runsToKeep(_ values: OptionValues) throws -> Int {
        let option = "--runs-to-keep"
        guard let value = values[option] else { return PublishedLayout.defaultRunsToKeep }
        guard let count = Int(value), count >= 1 else {
            throw ReportOptionsError.notPositive(option: option, value: value)
        }
        return count
    }
}
