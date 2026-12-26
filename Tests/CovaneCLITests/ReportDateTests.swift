import Foundation
import Testing

@testable import CovaneCLI

@Suite struct ReportDateTests {
    private let fallback = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func usesFallbackWhenSourceDateEpochIsUnsetOrEmpty() throws {
        #expect(try reportDate(environment: [:], now: fallback) == fallback)
        #expect(try reportDate(environment: ["SOURCE_DATE_EPOCH": ""], now: fallback) == fallback)
    }

    @Test func parsesValidUnixTimestamp() throws {
        let result = try reportDate(
            environment: ["SOURCE_DATE_EPOCH": "1781524800"], now: fallback)
        #expect(result == Date(timeIntervalSince1970: 1_781_524_800))
    }

    @Test(arguments: ["not-a-number", "-1", "12.5", " 100 "])
    func rejectsInvalidSourceDateEpoch(value: String) {
        #expect(throws: CommandError.self) {
            try reportDate(environment: ["SOURCE_DATE_EPOCH": value], now: fallback)
        }
    }
}
