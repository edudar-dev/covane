import Testing

@testable import CovaneCore

@Suite struct ReportColourTests {
    /// Room for the rounding of published colour conversions.
    private static let conversionTolerance = 0.002

    @Test func blackOnWhiteHasTheGreatestContrast() throws {
        let black = try #require(ReportColour(hex: "#000000"))
        let white = try #require(ReportColour(hex: "#ffffff"))
        #expect(abs(black.contrast(with: white) - 21) < Self.conversionTolerance)
        #expect(white.contrast(with: black) == black.contrast(with: white))
    }

    @Test(arguments: ["red", "#00", "#gggggg", "000000f"])
    func otherTextIsNotAColour(text: String) {
        #expect(ReportColour(hex: text) == nil)
    }

    /// Red's published OKLCH coordinates.
    @Test func oklchCoordinatesGiveTheSameColourAsTheirHexForm() throws {
        let red = ReportColour(lightness: 0.628, chroma: 0.2577, hue: 29.23)
        let hex = try #require(ReportColour(hex: "#ff0000"))
        #expect(red.difference(from: hex) < Self.conversionTolerance)
    }

    @Test func blackAndWhiteAreAFullLightnessApart() throws {
        let black = try #require(ReportColour(hex: "#000000"))
        let white = try #require(ReportColour(hex: "#ffffff"))
        #expect(abs(black.difference(from: white) - 1) < Self.conversionTolerance)
    }
}
