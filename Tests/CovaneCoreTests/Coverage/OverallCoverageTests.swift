import Testing

@testable import CovaneCore

extension Coverage {
    @Suite struct OverallCoverageTests {
        private func count(_ covered: Int, of total: Int) -> CoverageCount {
            CoverageCount(total: total, covered: covered)
        }

        private func overall(
            lines: CoverageCount, regions: CoverageCount? = nil, branches: CoverageCount? = nil
        ) -> OverallCoverage {
            OverallCoverage(
                lines: LineSummary(count: lines.total, covered: lines.covered), regions: regions,
                branches: branches, conditions: nil)
        }

        @Test func overallCoverageIsTheMeanOfTheMetricsShares() {
            let coverage = overall(lines: count(90, of: 100), regions: count(1, of: 2))
            #expect(coverage.percentText == "70.0%")
        }

        @Test func aMetricTheRowLacksStaysOutOfTheOverallMean() {
            let coverage = overall(lines: count(8, of: 10), branches: count(1, of: 1))
            #expect(coverage.percentText == "90.0%")
        }

        @Test func anOverallMeanExactlyOnALimitReachesItsTier() {
            #expect(overall(lines: count(29, of: 30), regions: count(5, of: 6)).tier() == .high)
        }

        @Test func anOverallMeanJustUnderALimitStaysBelowIt() {
            #expect(overall(lines: count(8_999, of: 10_000)).tier() == .medium)
        }

        @Test func theOverallBreakdownNamesEveryShare() {
            let coverage = overall(
                lines: count(9, of: 10), regions: count(3, of: 4), branches: count(1, of: 2))
            #expect(
                coverage.breakdown == "Overall 71.7%: lines 90.0%, regions 75.0%, branches 50.0%")
        }

    }
}
