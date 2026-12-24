import Foundation
import Testing

@testable import CovaneCore

/// 2026-12-01T08:30:00Z
private let buildDate = Date(timeIntervalSince1970: 1_796_113_800)

extension Coverage {
    @Suite struct RunTotalsTests {
        private let files = [
            FileTotals(relativePath: "Core/Model.swift", lines: LineSummary(count: 10, covered: 9)),
            FileTotals(relativePath: "App/View.swift", lines: LineSummary(count: 4, covered: 1)),
            FileTotals(relativePath: "App/Another.swift", lines: LineSummary(count: 6, covered: 6)),
        ]

        private func totals(commit: String? = "abc1234", tests: TestCounts? = nil) -> RunTotals {
            RunTotals(commit: commit, date: buildDate, tests: tests, files: files)
        }

        @Test func totalsListModulesByNameAndFilesByPathWithTheirLines() {
            let totals = totals()

            #expect(totals.lines == RunTotals.Lines(covered: 16, total: 20))
            #expect(totals.modules.map(\.name) == ["App", "Core"])
            #expect(totals.modules[0].lines == RunTotals.Lines(covered: 7, total: 10))
            #expect(totals.modules[0].files.map(\.path) == ["App/Another.swift", "App/View.swift"])
            #expect(totals.modules[0].files[1].lines == RunTotals.Lines(covered: 1, total: 4))
        }

        @Test func totalsReadBackEqualToWhatWasWritten() throws {
            let written = totals(tests: TestCounts(total: 12, failed: 1, skipped: 2))

            let read = try RunTotals(json: written.json())

            #expect(read == written)
        }

        @Test func totalsWithoutCommitOrTestsReadBackWithoutThem() throws {
            let read = try RunTotals(json: totals(commit: nil, tests: nil).json())

            #expect(read.commit == nil)
            #expect(read.tests == nil)
        }

        @Test func totalsWriteTheFormatVersionAndTheDateAsUTCText() throws {
            let text = String(decoding: try totals().json(), as: UTF8.self)

            #expect(text.contains(#""formatVersion" : 1"#))
            #expect(text.contains(#""date" : "2026-12-01T08:30:00Z""#))
        }

        @Test func totalsOfEqualRunsAreEqualBytes() throws {
            #expect(try totals().json() == totals().json())
        }

        @Test func totalsOfAnotherFormatVersionAreRefused() throws {
            let text = String(decoding: try totals().json(), as: UTF8.self)
                .replacingOccurrences(of: #""formatVersion" : 1"#, with: #""formatVersion" : 2"#)

            #expect(throws: RunTotalsError.unsupportedVersion(2)) {
                try RunTotals(json: Data(text.utf8))
            }
        }

        @Test func totalsKeepTheSubjectThroughAWriteAndRead() throws {
            let written = RunTotals(
                commit: "abc1234", subject: "Fix sorting", date: buildDate, tests: nil, files: files
            )

            let read = try RunTotals(json: written.json())

            #expect(read.subject == "Fix sorting")
        }

        @Test func totalsWithoutASubjectWriteNoSubjectField() throws {
            let text = String(decoding: try totals().json(), as: UTF8.self)

            #expect(!text.contains("subject"))
        }

        @Test func aFileWrittenBeforeSubjectsExistedStillReads() throws {
            let json = #"""
                {"formatVersion": 1, "commit": "abc1234", "date": "2026-12-01T08:30:00Z",
                 "lines": {"covered": 1, "total": 2}, "modules": []}
                """#

            let read = try RunTotals(json: Data(json.utf8))

            #expect(read.subject == nil)
        }

        private let unavailableTotals = RunTotals(
            unavailableBecause: "Package tests failed", commit: "abc1234", subject: nil,
            date: buildDate)

        @Test func unavailableTotalsReadBackEqualToWhatWasWritten() throws {
            #expect(try RunTotals(json: unavailableTotals.json()) == unavailableTotals)
        }

        @Test func unavailableTotalsHaveNoLinesAndNoModules() {
            #expect(unavailableTotals.unavailable == "Package tests failed")
            #expect(unavailableTotals.lines == RunTotals.Lines(covered: 0, total: 0))
            #expect(unavailableTotals.modules.isEmpty)
        }

        @Test func totalsOfARunWithCoverageLeaveOutTheUnavailableKey() throws {
            let text = String(decoding: try totals().json(), as: UTF8.self)

            #expect(!text.contains("unavailable"))
        }

        @Test func totalsWrittenBeforeUnavailableExistedStillRead() throws {
            let text = String(decoding: try totals().json(), as: UTF8.self)

            let read = try RunTotals(json: Data(text.utf8))

            #expect(read.unavailable == nil)
        }

        @Test func aRunWithoutCoverageCannotBeComparedWith() {
            #expect(throws: RunTotalsError.noCoverage(reason: "Package tests failed")) {
                try unavailableTotals.requireCoverage()
            }
        }

        @Test func aRunWithCoverageCanBeComparedWith() throws {
            try totals().requireCoverage()
        }

        @Test func incompleteCoverageTotalsRoundTripWithoutChangingFormatVersion() throws {
            let written = RunTotals(
                commit: "abc1234", date: buildDate, tests: nil, files: files,
                incompleteCoverage: true)

            let read = try RunTotals(json: written.json())

            #expect(read == written)
            #expect(read.incompleteCoverage == true)
            #expect(!read.hasCompleteCoverage)
            #expect(read.formatVersion == RunTotals.currentFormatVersion)
        }

        @Test func completeRunTotalsLeaveOutTheIncompleteCoverageKey() throws {
            let text = String(decoding: try totals().json(), as: UTF8.self)

            #expect(!text.contains("incompleteCoverage"))
        }

        @Test func olderTotalsWithoutIncompleteCoverageDecodeAsComplete() throws {
            let json = #"""
                {"formatVersion": 1, "commit": "abc1234", "date": "2026-12-01T08:30:00Z",
                 "lines": {"covered": 1, "total": 2}, "modules": []}
                """#

            let read = try RunTotals(json: Data(json.utf8))

            #expect(read.incompleteCoverage == nil)
            #expect(read.hasCompleteCoverage)
            try read.requireCoverage()
        }

        @Test func anIncompleteRunCannotBeComparedWith() {
            let incomplete = RunTotals(
                commit: "abc1234", date: buildDate, tests: nil, files: files,
                incompleteCoverage: true)

            #expect(throws: RunTotalsError.incompleteCoverage) {
                try incomplete.requireCoverage()
            }
        }

        @Test func groupedTestCountsRoundTripWithoutChangingFormatVersion() throws {
            let groups = [
                RunTotals.TestGroup(
                    label: "smoke", counts: TestCounts(total: 2, failed: 1, skipped: 0),
                    seconds: 1.25)
            ]
            let written = RunTotals(
                commit: nil, date: buildDate, tests: groups[0].counts, files: [], testGroups: groups
            )
            let read = try RunTotals(json: written.json())
            #expect(read.testGroups == groups)
            #expect(read.formatVersion == RunTotals.currentFormatVersion)
        }

        @Test func olderGroupedTestCountsWithoutSecondsDecodeAsNil() throws {
            let json = #"""
                {"formatVersion": 1, "date": "2026-12-01T08:30:00Z",
                 "lines": {"covered": 0, "total": 0}, "modules": [],
                 "testGroups": [{"label": "unit", "counts": {"total": 5, "failed": 0, "skipped": 0}}]}
                """#
            let read = try RunTotals(json: Data(json.utf8))
            #expect(read.testGroups?.first?.seconds == nil)
        }

    }
}
