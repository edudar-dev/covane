import Testing

@testable import CovaneCore

extension Site {
    @Suite struct IndexPageLayoutTests {
        // The sign is the direction indicator, so the stylesheet draws no second one.
        @Test func changeValuesGetNoGeneratedMarks() {
            let marks = SiteStylesheet.contents.split(whereSeparator: \.isNewline).filter {
                $0.contains(".change") && ($0.contains("::before") || $0.contains("::after"))
            }
            #expect(marks == [])
        }
    }
}
