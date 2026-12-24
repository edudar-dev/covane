import Testing

@testable import CovaneCore

extension Coverage {
    @Suite struct SeriesEndLabelsTests {
        private let chartHeight = 160.0
        private let lineHeight = SeriesEndLabels.lineHeight

        @Test func labelsWithRoomStayBesideTheirLines() {
            #expect(SeriesEndLabels.spread([100, 40], within: chartHeight) == [100, 40])
        }

        @Test func overlappingLabelsMoveApartInTheirOrder() {
            #expect(
                SeriesEndLabels.spread([51, 50, 50], within: chartHeight)
                    == [50 + 2 * lineHeight, 50, 50 + lineHeight])
        }

        @Test func labelsAtTheFootOfTheChartStackUpwards() {
            let foot = chartHeight - lineHeight / 2
            #expect(
                SeriesEndLabels.spread([156, 156], within: chartHeight)
                    == [foot - lineHeight, foot])
        }

        @Test func aLabelAtTheTopOfTheChartStaysInside() {
            #expect(SeriesEndLabels.spread([4], within: chartHeight) == [lineHeight / 2])
        }
    }
}
