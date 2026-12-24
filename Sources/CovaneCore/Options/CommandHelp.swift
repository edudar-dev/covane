/// What `--help` and `-h` print, for `covane` and each of its commands.
public enum CommandHelp {
    /// The help the arguments ask for, or nil when they ask for work. `--help` and `-h`
    /// count only where an option is expected, so either can still be an option's value
    /// (`--subject -h`).
    public static func text(for arguments: [String]) -> String? {
        let command = commands.first { $0.word == arguments.first }
        guard asksForHelp(options: arguments.dropFirst(command == nil ? 0 : 1)) else {
            return nil
        }
        guard let command else { return reportHelp }
        return "\(command.summary).\n\n\(command.usage)"
    }

    private struct Command {
        let word: String
        let summary: String
        let usage: String
    }

    private static let commands = [
        Command(
            word: TimeOptions.commandWord, summary: "Run a command and write measured test timing",
            usage: TimeOptions.usage),
        Command(
            word: HistoryOptions.commandWord, summary: "Write the page that lists published runs",
            usage: HistoryOptions.usage),
        Command(
            word: PublishOptions.commandWord,
            summary: "Publish a report to a Pages ref or destination",
            usage: PublishOptions.usage),
        Command(
            word: RecordOptions.commandWord, summary: "Run a command and write JUnit XML",
            usage: RecordOptions.usage),
        Command(
            word: UnavailableOptions.commandWord, summary: "Write a run that has no coverage",
            usage: UnavailableOptions.usage),
        Command(
            word: ColorsOptions.commandWord, summary: "Print a report's colours as settings",
            usage: ColorsOptions.usage),
    ]

    private static var reportHelp: String {
        let width = commands.map(\.word.count).max() ?? 0
        let list = commands.map { command in
            let gap = String(repeating: " ", count: width - command.word.count + columnGap)
            return "  covane \(command.word)\(gap)\(command.summary)"
        }
        return """
            Write a static HTML coverage report from an llvm-cov export.

            \(ReportOptions.usage)

            Other commands:
            \(list.joined(separator: "\n"))

            covane <command> --help shows a command's usage.
            """
    }

    private static let columnGap = 3

    /// Every option takes a value, so options sit at every other place; `--` ends options.
    private static func asksForHelp(options: ArraySlice<String>) -> Bool {
        for index in stride(from: options.startIndex, to: options.endIndex, by: 2) {
            if options[index] == "--" { return false }
            if ["--help", "-h"].contains(options[index]) { return true }
        }
        return false
    }
}
