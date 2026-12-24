import CovaneCore
import Testing

extension Options {
    @Suite struct ColorsOptionsTests {
        @Test func noArgumentIsNeeded() {
            #expect(throws: Never.self) { try ColorsOptions(arguments: []) }
        }

        @Test(arguments: [["--output", "site"], ["site"]])
        func anArgumentOfItsOwnIsRejected(arguments: [String]) {
            #expect(throws: ReportOptionsError.self) { try ColorsOptions(arguments: arguments) }
        }
    }
}
