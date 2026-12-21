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

    @Test func namespaceDeclarationsAreInheritedWithinTheirScope() throws {
        let svg =
            ##"<s:svg xmlns:s="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink"><s:g><s:use xlink:href="#circle"/></s:g></s:svg>"##
        #expect(try ReportIcon(svg: Data(svg.utf8)).dataURL.hasPrefix("data:image/svg+xml;base64,"))
    }

    @Test(arguments: [
        "not XML", "<svg>", "<html/>", "<svg/>",
        "<!DOCTYPE svg><svg xmlns=\"http://www.w3.org/2000/svg\"/>",
        #"<svg xmlns="http://www.w3.org/2000/svg"><text>&#0;</text></svg>"#,
        #"<svg xmlns="http://www.w3.org/2000/svg"><text>&#xFFFF;</text></svg>"#,
        "<svg xmlns=\"http://www.w3.org/2000/svg\"><text>\u{0000}</text></svg>",
        ##"<svg xmlns="http://www.w3.org/2000/svg"><use xlink:href="#x"/></svg>"##,
        #"<svg xmlns="http://www.w3.org/2000/svg"><other:rect/></svg>"#,
        #"<svg xmlns="http://www.w3.org/2000/svg"><g xmlns:custom="urn:x"/><custom:rect/></svg>"#,
        #"<svg xmlns="http://www.w3.org/2000/svg" xmlns:xml="urn:x"/>"#,
        #"<svg xmlns="http://www.w3.org/2000/svg" xmlns:a="urn:x" xmlns:b="urn:x" a:k="1" b:k="2"/>"#,
    ])
    func rejectsInvalidSVG(xml: String) {
        #expect(throws: (any Error).self) { try ReportIcon(svg: Data(xml.utf8)) }
    }
}
