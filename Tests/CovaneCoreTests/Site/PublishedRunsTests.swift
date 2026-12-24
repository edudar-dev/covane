import Foundation
import Testing

@testable import CovaneCore

extension Site {
    @Suite struct PublishedRunsTests {
        private let oneDay: TimeInterval = 86_400

        /// 2026-12-01T08:30:00Z
        private let newestDate = Date(timeIntervalSince1970: 1_796_113_800)

        private let coveredFiles = [
            FileTotals(relativePath: "Core/Model.swift", lines: LineSummary(count: 10, covered: 9))
        ]

        private func run(commit: String, daysAgo: Int) -> RunTotals {
            RunTotals(
                commit: commit, date: newestDate - Double(daysAgo) * oneDay, tests: nil,
                files: coveredFiles)
        }

        private func runWithoutCoverage(commit: String, daysAgo: Int) -> RunTotals {
            RunTotals(
                unavailableBecause: "The package tests failed", commit: commit, subject: nil,
                date: newestDate - Double(daysAgo) * oneDay)
        }

        @Test func baselineIsTheNewestRunByDateWhateverTheOrderGiven() {
            let runs = [
                run(commit: "old", daysAgo: 3), run(commit: "new", daysAgo: 1),
                run(commit: "mid", daysAgo: 2),
            ]

            #expect(RunTotals.baseline(among: runs)?.commit == "new")
        }

        @Test func baselineSkipsNewerRunsWithoutCoverage() {
            let runs = [
                runWithoutCoverage(commit: "failed", daysAgo: 0), run(commit: "good", daysAgo: 1),
                run(commit: "older", daysAgo: 2),
            ]

            #expect(RunTotals.baseline(among: runs)?.commit == "good")
        }

        @Test func baselineIsNilWithoutRuns() {
            #expect(RunTotals.baseline(among: []) == nil)
        }

        private func incompleteRun(commit: String, daysAgo: Int) -> RunTotals {
            RunTotals(
                commit: commit, date: newestDate - Double(daysAgo) * oneDay, tests: nil,
                files: coveredFiles, incompleteCoverage: true)
        }

        @Test func baselineIsNilWhenNoRunHasCoverage() {
            let runs = [
                runWithoutCoverage(commit: "a", daysAgo: 0),
                runWithoutCoverage(commit: "b", daysAgo: 1),
            ]

            #expect(RunTotals.baseline(among: runs) == nil)
        }

        @Test func baselineSkipsNewerIncompleteRuns() {
            let runs = [
                incompleteRun(commit: "partial", daysAgo: 0), run(commit: "good", daysAgo: 1),
                run(commit: "older", daysAgo: 2),
            ]

            #expect(RunTotals.baseline(among: runs)?.commit == "good")
        }

        @Test func baselineIsNilWhenOnlyIncompleteRunsExist() {
            let runs = [
                incompleteRun(commit: "a", daysAgo: 0),
                runWithoutCoverage(commit: "b", daysAgo: 1),
            ]

            #expect(RunTotals.baseline(among: runs) == nil)
        }

    }
}
