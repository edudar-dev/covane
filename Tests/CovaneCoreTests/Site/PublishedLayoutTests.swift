import Foundation
import Testing

@testable import CovaneCore

extension Site {
    @Suite struct PublishedLayoutTests {
        private let oneDay: TimeInterval = 86_400

        /// 2026-12-01T08:30:00Z
        private let newestDate = Date(timeIntervalSince1970: 1_796_113_800)

        private let fullCommit = "0123456789abcdef0123456789abcdef01234567"

        private func run(folder: String, daysAgo: Int) -> HistoryRun {
            HistoryRun(
                folder: folder,
                totals: RunTotals(
                    unavailableBecause: "The package tests failed", commit: folder, subject: nil,
                    date: newestDate - Double(daysAgo) * oneDay))
        }

        @Test(arguments: [
            ("0123456789abcdef0123456789abcdef01234567", "0123456"),
            (
                "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
                "0123456"
            ),
            ("abc1234", "abc1234"),
            ("r12345", "r12345"),
            ("build-42.1_rc", "build-42.1_rc"),
        ])
        func runFolderShortensFullHexSHAsAndKeepsSafeRunIDs(
            commit: String, expected: String
        ) throws {
            #expect(try PublishedLayout.runFolder(forCommit: commit) == expected)
        }

        @Test(arguments: ["", ".", "..", ".hidden", "../../x", "a/b", "a b", "v1:0"])
        func runFolderRejectsUnsafeRunIDs(commit: String) {
            #expect(throws: PublishError.notACommit(commit)) {
                try PublishedLayout.runFolder(forCommit: commit)
            }
        }

        @Test func pruningDropsTheOldestRunsPastTheLimit() {
            let runs = [
                run(folder: "ccccccc", daysAgo: 1), run(folder: "aaaaaaa", daysAgo: 3),
                run(folder: "bbbbbbb", daysAgo: 2), run(folder: "ddddddd", daysAgo: 0),
            ]

            #expect(
                Set(PublishedLayout.foldersToPrune(among: runs, keeping: 2, publishing: "ddddddd"))
                    == [
                        "aaaaaaa", "bbbbbbb",
                    ])
        }

        @Test func pruningNothingWhileWithinTheLimit() {
            let runs = [run(folder: "aaaaaaa", daysAgo: 1), run(folder: "bbbbbbb", daysAgo: 0)]

            #expect(
                PublishedLayout.foldersToPrune(among: runs, keeping: 2, publishing: "aaaaaaa")
                    .isEmpty)
        }

        @Test func pruningBreaksADateTieByFolderName() {
            let runs = [
                run(folder: "aaaaaaa", daysAgo: 0), run(folder: "bbbbbbb", daysAgo: 0),
                run(folder: "ccccccc", daysAgo: 0),
            ]

            #expect(
                PublishedLayout.foldersToPrune(among: runs, keeping: 2, publishing: "ccccccc")
                    == ["bbbbbbb"])
        }

        @Test func pruningKeepsTheRunJustPublishedEvenWhenItIsTheOldest() {
            let runs = [
                run(folder: "aaaaaaa", daysAgo: 0), run(folder: "bbbbbbb", daysAgo: 1),
                run(folder: "ccccccc", daysAgo: 9),
            ]

            #expect(
                Set(PublishedLayout.foldersToPrune(among: runs, keeping: 2, publishing: "ccccccc"))
                    == ["bbbbbbb"])
        }

        @Test func pruningToOneRunKeepsOnlyTheRunJustPublished() {
            let runs = [run(folder: "aaaaaaa", daysAgo: 0), run(folder: "bbbbbbb", daysAgo: 1)]

            #expect(
                PublishedLayout.foldersToPrune(among: runs, keeping: 1, publishing: "bbbbbbb")
                    == ["aaaaaaa"])
        }

        @Test func noReasonWhenTestsAndReportSucceeded() {
            #expect(UnavailableReason.forOutcomes(tests: .success, report: .success) == nil)
        }

        @Test func noReasonWhenTestsFailedAndReportSucceeded() {
            #expect(UnavailableReason.forOutcomes(tests: .failure, report: .success) == nil)
        }

        @Test(arguments: [ActionOutcome.failure, .skipped, .cancelled])
        func failedTestsWithoutAReportGiveTheTestsFailedReason(report: ActionOutcome) {
            #expect(
                UnavailableReason.forOutcomes(tests: .failure, report: report)
                    == "The package tests failed")
        }

        @Test(arguments: [ActionOutcome.skipped, .cancelled])
        func testsThatDidNotRunGiveTheDidNotRunReason(tests: ActionOutcome) {
            #expect(
                UnavailableReason.forOutcomes(tests: tests, report: .skipped)
                    == "The package tests did not run")
        }

        @Test(arguments: [ActionOutcome.failure, .skipped, .cancelled])
        func aReportThatWasNotBuiltGivesTheReportReason(report: ActionOutcome) {
            #expect(
                UnavailableReason.forOutcomes(tests: .success, report: report)
                    == "The coverage report could not be built")
        }

        @Test func theRedirectPageRefreshesToTheNewestRunWithoutScript() {
            let html = RootRedirectPage(title: "Kit", latestRunFolder: "abc1234").html

            #expect(
                html.contains(
                    "<meta http-equiv=\"refresh\" content=\"0; url=tests/abc1234/index.html\">"))
            #expect(html.contains("<title>Kit</title>"))
            #expect(!html.contains("<script"))
        }

        @Test func theRedirectPageEscapesTheTitle() {
            #expect(
                RootRedirectPage(title: "A <b> & C", latestRunFolder: "abc1234").html.contains(
                    "<title>A &lt;b&gt; &amp; C</title>"))
        }

    }
}
