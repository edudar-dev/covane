import Foundation
import Testing

@testable import CovaneCore

@Suite struct ReportIconTests {
    private static let svg =
        #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 10 10"><circle cx="5" cy="5" r="4"/></svg>"#

    @Test func svgIsEmbeddedAsAnImageDataURL() throws {
        let icon = try ReportIcon(svg: Data(Self.svg.utf8))
        #expect(
            icon.dataURL == "data:image/svg+xml;base64," + Data(Self.svg.utf8).base64EncodedString()
        )
    }

    @Test(arguments: [
        "not XML", "<svg>", "<html/>", "<svg/>",
        "<!DOCTYPE svg><svg xmlns=\"http://www.w3.org/2000/svg\"/>",
    ])
    func rejectsInvalidSVG(xml: String) {
        #expect(throws: (any Error).self) { try ReportIcon(svg: Data(xml.utf8)) }
    }
}
