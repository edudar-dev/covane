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
    private static let svgNamespace = "http://www.w3.org/2000/svg"
    private static let xmlNamespace = "http://www.w3.org/XML/1998/namespace"
    private static let xmlnsNamespace = "http://www.w3.org/2000/xmlns/"

    private struct ExpandedName: Hashable {
        let namespace: String
        let localName: String
    }

    private var namespaceStack: [[String: String]] = []

    mutating func didStartElement(_ element: String, attributes: [String: String]) throws {
        var bindings = namespaceStack.last ?? ["xml": Self.xmlNamespace]
        for (name, uri) in attributes where name == "xmlns" || name.hasPrefix("xmlns:") {
            let prefix = name == "xmlns" ? "" : String(name.dropFirst("xmlns:".count))
            guard !prefix.contains(":"), prefix != "xmlns", uri != Self.xmlnsNamespace,
                (prefix == "xml") == (uri == Self.xmlNamespace),
                prefix.isEmpty || !uri.isEmpty,
                name == "xmlns"
                    || prefix.unicodeScalars.first.map(XMLDocumentParser.isNameStart) == true
            else { throw AppearanceError.invalidSVG }
            bindings[prefix] = uri
        }
        let name = try expandedName(element, in: bindings, defaultNamespace: bindings[""] ?? "")
        if namespaceStack.isEmpty,
            name != ExpandedName(namespace: Self.svgNamespace, localName: "svg")
        {
            throw AppearanceError.invalidSVG
        }
        var names: Set<ExpandedName> = []
        // Unprefixed attributes are never in the default element namespace.
        for attribute in attributes.keys
        where attribute != "xmlns" && !attribute.hasPrefix("xmlns:") {
            let name = try expandedName(attribute, in: bindings, defaultNamespace: "")
            guard names.insert(name).inserted else { throw AppearanceError.invalidSVG }
        }
        namespaceStack.append(bindings)
    }

    mutating func foundCharacters(_ string: String) {}
    mutating func didEndElement(_ element: String) { namespaceStack.removeLast() }

    private func expandedName(
        _ name: String, in bindings: [String: String], defaultNamespace: String
    ) throws -> ExpandedName {
        let parts = name.split(separator: ":", omittingEmptySubsequences: false)
        if parts.count == 1 {
            return ExpandedName(namespace: defaultNamespace, localName: name)
        }
        guard parts.count == 2, !parts[0].isEmpty,
            parts[1].unicodeScalars.first.map(XMLDocumentParser.isNameStart) == true,
            let namespace = bindings[String(parts[0])], !namespace.isEmpty
        else { throw AppearanceError.invalidSVG }
        return ExpandedName(namespace: namespace, localName: String(parts[1]))
    }
}
