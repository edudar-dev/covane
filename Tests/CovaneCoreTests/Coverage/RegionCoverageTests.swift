import Foundation
import Testing

@testable import CovaneCore

extension Coverage {
    @Suite struct RegionCoverageTests {
        private let sourcesRoot = "/checkout/Sources"
        private let firstFileRegions = CoverageCount(total: 5, covered: 3)
        private let secondFileRegions = CoverageCount(total: 4, covered: 4)
        private let moduleRegions = CoverageCount(total: 9, covered: 7)

        private func export(summaries: [String?]) throws -> CoverageExport {
            let files = summaries.enumerated().map { index, summary in
                let summaryField = summary.map { #", "summary": \#($0)"# } ?? ""
                return
                    #"{"filename": "\#(sourcesRoot)/Kit/\#(index).swift", "segments": []\#(summaryField)}"#
            }
            let json =
                #"{"type": "llvm.coverage.json.export", "version": "3.0.1", "data": [{"files": ["#
                + files.joined(separator: ",") + "]}]}"
            return try CoverageExport(json: Data(json.utf8))
        }

        private func summary(_ regions: CoverageCount) -> String {
            #"{"regions": {"count": \#(regions.total), "covered": \#(regions.covered)}}"#
        }

        private func totals(summaries: [String?]) throws -> (RunTotals, json: String) {
            let site = try CoverageSite(
                export: export(summaries: summaries),
                sourceRoots: [SourceRoot(folder: sourcesRoot)],
                title: "Kit", tests: nil,
                commit: nil, date: Date(timeIntervalSince1970: 0), readSource: { _ in "" })
            let json = try #require(site.files.first { $0.path == RunTotals.fileName }?.contents)
            return (try RunTotals(json: Data(json.utf8)), json)
        }

        private func recorded(_ count: CoverageCount) -> RunTotals.Lines {
            RunTotals.Lines(covered: count.covered, total: count.total)
        }

        @Test func regionsAreReadFromEachFilesSummary() throws {
            let files = try export(summaries: [summary(firstFileRegions)]).files
            #expect(files.map(\.regionCount) == [firstFileRegions])
        }

        @Test func aFileWithoutASummaryHasNoRegionData() throws {
            #expect(try export(summaries: [nil]).files.map(\.regionCount) == [nil])
        }

        @Test func aFileWithNoRegionsHasNoRegionData() throws {
            let empty = summary(CoverageCount(total: 0, covered: 0))
            #expect(try export(summaries: [empty]).files.map(\.regionCount) == [nil])
        }

        @Test func aSummaryWithoutRegionCountsFailsDecoding() {
            #expect(throws: DecodingError.self) { try export(summaries: ["{}"]) }
        }

        @Test func totalsRecordTheRegionsOfTheRun() throws {
            let (run, _) = try totals(summaries: [
                summary(firstFileRegions), summary(secondFileRegions),
            ])
            #expect(run.regions == recorded(moduleRegions))
        }

        @Test func totalsRecordTheRegionsOfEachModule() throws {
            let (run, _) = try totals(summaries: [
                summary(firstFileRegions), summary(secondFileRegions),
            ])
            #expect(run.modules.map(\.regions) == [recorded(moduleRegions)])
        }

        @Test func totalsRecordTheRegionsOfEachFileThatHasThem() throws {
            let (run, _) = try totals(summaries: [summary(firstFileRegions), nil])
            #expect(
                run.modules.flatMap(\.files).map(\.regions) == [recorded(firstFileRegions), nil])
        }

        @Test func totalsWithoutRegionDataHaveNoRegionsKey() throws {
            #expect(try !totals(summaries: [nil]).json.contains("regions"))
        }

    }
}
