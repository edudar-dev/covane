import Foundation

/// A project SVG embedded in image context, never inserted into the report's DOM as markup.
public struct ReportIcon: Sendable {
    public let dataURL: String

    public init(svg: Data) throws {
        guard let xml = String(data: svg, encoding: .utf8), !xml.contains("<!DOCTYPE") else {
            throw AppearanceError.invalidSVG
        }
        var reader = SVGReader()
        var parser = XMLDocumentParser(xml: xml)
        do {
            try parser.parse(into: &reader)
        } catch {
            throw AppearanceError.invalidSVG
        }
        dataURL = "data:image/svg+xml;base64,\(svg.base64EncodedString())"
    }
}

private struct SVGReader: XMLDocumentReader {
    private var hasRoot = false

    mutating func didStartElement(_ element: String, attributes: [String: String]) throws {
        guard !hasRoot else { return }
        guard element == "svg", attributes["xmlns"] == "http://www.w3.org/2000/svg" else {
            throw AppearanceError.invalidSVG
        }
        hasRoot = true
    }

    mutating func foundCharacters(_ string: String) {}
    mutating func didEndElement(_ element: String) {}
}
