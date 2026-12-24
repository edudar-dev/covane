import Testing

@testable import CovaneCore

extension Coverage {
    @Suite struct SeriesEndLabelsTests {
        private let chartHeight = 160.0
        private let lineHeight = SeriesEndLabels.lineHeight
        private let labelRoom = SeriesEndLabels.labelRoom

        private func sameColumn(_ centres: [Double]) -> [SeriesEndLabels.End] {
            centres.map { SeriesEndLabels.End(x: 0, y: $0) }
        }

        @Test func labelsWithRoomStayBesideTheirLines() {
            #expect(
                SeriesEndLabels.spread(sameColumn([100, 40]), within: chartHeight) == [100, 40])
        }

        @Test func overlappingLabelsMoveApartInTheirOrder() {
            #expect(
                SeriesEndLabels.spread(sameColumn([51, 50, 50]), within: chartHeight)
                    == [50 + 2 * lineHeight, 50, 50 + lineHeight])
        }

        @Test func labelsAtTheFootOfTheChartStackUpwards() {
            let foot = chartHeight - lineHeight / 2
            #expect(
                SeriesEndLabels.spread(sameColumn([156, 156]), within: chartHeight)
                    == [foot - lineHeight, foot])
        }

        @Test func aLabelAtTheTopOfTheChartStaysInside() {
            #expect(
                SeriesEndLabels.spread(sameColumn([4]), within: chartHeight) == [lineHeight / 2])
        }

        @Test func labelsApartHorizontallyDoNotPushEachOther() {
            let ends = [
                SeriesEndLabels.End(x: 0, y: 80),
                SeriesEndLabels.End(x: labelRoom, y: 80),
            ]
            #expect(SeriesEndLabels.spread(ends, within: chartHeight) == [80, 80])
        }

        @Test func labelsWithinLabelRoomStillMoveApart() {
            let ends = [
                SeriesEndLabels.End(x: 0, y: 80),
                SeriesEndLabels.End(x: labelRoom - 1, y: 80),
            ]
            #expect(
                SeriesEndLabels.spread(ends, within: chartHeight) == [80, 80 + lineHeight])
        }

        @Test func anUnrelatedLabelAtTheFootDoesNotPushAnotherColumnUp() {
            let foot = chartHeight - lineHeight / 2
            let ends = [
                SeriesEndLabels.End(x: 0, y: foot),
                SeriesEndLabels.End(x: labelRoom, y: foot),
                SeriesEndLabels.End(x: labelRoom, y: foot),
            ]
            #expect(
                SeriesEndLabels.spread(ends, within: chartHeight)
                    == [foot, foot - lineHeight, foot])
        }

        @Test func aMiddleLabelClearsBothColumnsWithoutMovingTheOuterOnesTogether() {
            let ends = [
                SeriesEndLabels.End(x: 0, y: 50),
                SeriesEndLabels.End(x: labelRoom * 0.75, y: 51),
                SeriesEndLabels.End(x: labelRoom * 1.5, y: 49),
            ]
            #expect(
                SeriesEndLabels.spread(ends, within: chartHeight)
                    == [50, 50 + lineHeight, 49])
        }
    }
}
