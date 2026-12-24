import CovaneCore
import Testing

@Suite enum Options {}

extension Options {
    @Suite struct CommandHelpTests {
        private static let commandUsages = [
            (TimeOptions.commandWord, TimeOptions.usage),
            (HistoryOptions.commandWord, HistoryOptions.usage),
            (PublishOptions.commandWord, PublishOptions.usage),
            (RecordOptions.commandWord, RecordOptions.usage),
            (UnavailableOptions.commandWord, UnavailableOptions.usage),
            (ColorsOptions.commandWord, ColorsOptions.usage),
        ]

        @Test(arguments: ["--help", "-h"])
        func helpShowsTheReportUsage(flag: String) throws {
            let help = try #require(CommandHelp.text(for: [flag]))

            #expect(help.contains(ReportOptions.usage))
        }

        @Test(arguments: commandUsages.map(\.0))
        func helpNamesEveryOtherCommand(command: String) throws {
            let help = try #require(CommandHelp.text(for: ["--help"]))

            #expect(help.contains("covane \(command) "))
        }

        @Test(arguments: commandUsages)
        func helpOfACommandShowsItsOwnUsage(command: String, usage: String) throws {
            let help = try #require(CommandHelp.text(for: [command, "--help"]))

            #expect(help.contains(usage))
            #expect(!help.contains(ReportOptions.usage))
        }

        @Test func helpIsFoundAfterOtherOptions() {
            #expect(CommandHelp.text(for: ["--output", "site", "-h"]) != nil)
        }

        @Test(arguments: [
            [], ["--output", "site"], ["publish"], ["publish", "--subject", "-h"],
            ["--title", "--help", "--output", "site"],
            [
                "record", "--output", "out.xml", "--suite", "s", "--name", "n", "--", "app",
                "--help",
            ],
            ["record", "--output", "out.xml", "--suite", "s", "--name", "n", "--", "app", "-h"],
        ])
        func argumentsThatAskForWorkGetNoHelp(arguments: [String]) {
            #expect(CommandHelp.text(for: arguments) == nil)
        }

        @Test func helpDocumentsUniversalPublishingAndBaselineFlags() throws {
            let reportHelp = try #require(CommandHelp.text(for: ["--help"]))
            #expect(reportHelp.contains("--pages-ref"))
            #expect(reportHelp.contains("--published"))
            #expect(reportHelp.contains("--remote"))

            let publishHelp = try #require(CommandHelp.text(for: ["publish", "--help"]))
            #expect(publishHelp.contains("--pages-ref"))
            #expect(publishHelp.contains("--output"))
            #expect(publishHelp.contains("--remote"))
        }

    }
}
