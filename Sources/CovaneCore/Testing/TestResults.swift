import Foundation

/// The test cases of one run, read from JUnit XML such as `swift test --xunit-output`
/// writes. Values only; reading the files is the command's job.
public struct TestResults: Sendable, Equatable {
    public struct Group: Sendable, Equatable {
        public let label: String?
        public let cases: [TestCase]
        public var counts: TestCounts { TestResults(cases: cases).counts }
        /// Sum of case durations when any case in the group recorded `time`; nil otherwise.
        public var seconds: Double? { TestResults.totalSeconds(of: cases) }
    }

    /// Groups in first-seen order; unlabelled files share the nil-labelled group.
    public let groups: [Group]

    public struct CaseDetails: Sendable, Equatable {
        public struct Entry: Sendable, Equatable {
            public let label: String
            public let value: String

            public init(label: String, value: String) {
                self.label = label
                self.value = value
            }
        }

        public struct Link: Sendable, Equatable {
            public let label: String
            public let url: String

            public init(label: String, url: String) {
                self.label = label
                self.url = url
            }
        }

        public let title: String?
        /// Preserved in document order when a testcase repeats `covane.note`.
        public let notes: [String]
        /// Ordered `covane.detail.<label>` entries, preserving exact label casing and duplicates.
        public let entries: [Entry]
        /// Ordered `covane.link.<label>` entries accepting `https://` URLs only (D3).
        public let links: [Link]

        public init(
            title: String? = nil, notes: [String] = [], entries: [Entry] = [], links: [Link] = []
        ) {
            self.title = title
            self.notes = notes
            self.entries = entries
            self.links = links
        }

        public var isEmpty: Bool {
            title == nil && notes.isEmpty && entries.isEmpty && links.isEmpty
        }

        /// Accepts only `https://` URLs with a non-empty host and no whitespace or control characters (D3).
        static func isSafeHTTPSURL(_ value: String) -> Bool {
            guard value.lowercased().hasPrefix("https://"),
                !value.unicodeScalars.contains(where: {
                    $0.value <= 0x20 || $0.value == 0x7F
                        || CharacterSet.whitespacesAndNewlines.contains($0)
                }),
                let components = URLComponents(string: value),
                components.scheme?.lowercased() == "https",
                let host = components.host, !host.isEmpty
            else {
                return false
            }
            return true
        }
    }

    public struct TestCase: Sendable, Equatable {
        /// The case's `classname`, or its suite's name when it has none.
        public let suite: String
        public let name: String
        /// Nil when the XML gives no time.
        public let seconds: Double?
        public let outcome: Outcome
        /// Optional `covane.*` metadata from `<testcase><properties>`. Nil when none are valid.
        public let details: CaseDetails?

        public init(
            suite: String, name: String, seconds: Double?, outcome: Outcome,
            details: CaseDetails? = nil
        ) {
            self.suite = suite
            self.name = name
            self.seconds = seconds
            self.outcome = outcome
            self.details = details.flatMap { $0.isEmpty ? nil : $0 }
        }
    }

    public enum Outcome: Sendable, Equatable {
        case passed
        /// A `<failure>` or an `<error>`: its `message` attribute and its text.
        case failed(message: String, details: String)
        case skipped(message: String)
    }

    /// In document order.
    public let cases: [TestCase]
    /// Sum of case durations when any case recorded `time`; nil otherwise.
    public var seconds: Double? { Self.totalSeconds(of: cases) }

    private static func totalSeconds(of cases: [TestCase]) -> Double? {
        let durations = cases.compactMap(\.seconds)
        return durations.isEmpty ? nil : durations.reduce(0, +)
    }

    /// - Throws: `TestResultsError` when the data isn't well-formed XML or its root is
    ///   neither `<testsuites>` nor `<testsuite>`.
    public init(junitXML: Data, label: String? = nil) throws {
        guard let xml = String(data: junitXML, encoding: .utf8) else {
            throw TestResultsError.malformedXML(line: 1, column: 1)
        }
        var reader = JUnitReader()
        var parser = XMLDocumentParser(xml: xml)
        try parser.parse(into: &reader)
        cases = reader.cases
        groups = [Group(label: label, cases: reader.cases)]
    }

    public init(cases: [TestCase]) {
        self.cases = cases
        groups = [Group(label: nil, cases: cases)]
    }

    /// The cases of several runs, such as the XCTest and Swift Testing files of one
    /// `swift test`, in the order given.
    public init(merging results: [TestResults]) {
        cases = results.flatMap(\.cases)
        var merged: [Group] = []
        for group in results.flatMap(\.groups) {
            if let index = merged.firstIndex(where: { $0.label == group.label }) {
                merged[index] = Group(label: group.label, cases: merged[index].cases + group.cases)
            } else {
                merged.append(group)
            }
        }
        groups = merged
    }

    public var counts: TestCounts {
        var failed = 0
        var skipped = 0
        for testCase in cases {
            switch testCase.outcome {
            case .passed: break
            case .failed: failed += 1
            case .skipped: skipped += 1
            }
        }
        return TestCounts(total: cases.count, failed: failed, skipped: skipped)
    }
}

public enum TestResultsError: Error, Equatable {
    case malformedXML(line: Int, column: Int)
    case notJUnit(root: String)
}

/// Collects cases as `XMLDocumentParser` walks the document. A case is passed unless a
/// `<failure>`, `<error>` or `<skipped>` inside it says otherwise; other elements, such
/// as `<system-out>`, are ignored.
private struct JUnitReader: XMLDocumentReader {
    static let roots: Set = ["testsuites", "testsuite"]

    private(set) var root: String?
    private(set) var cases: [TestResults.TestCase] = []

    private var suiteNames: [String] = []
    private var openCase: (suite: String, name: String, seconds: Double?)?
    private var outcome = TestResults.Outcome.passed
    /// The `message` of the open `<failure>` or `<error>` and the text read so far.
    private var openFailure: (message: String, text: String)?
    private var caseChildDepth = 0
    private var inCaseProperties = false
    private var propertiesChildDepth = 0
    private var caseProperties = CaseDetailsBuilder()

    mutating func didStartElement(_ element: String, attributes: [String: String]) throws {
        if root == nil {
            root = element
            guard Self.roots.contains(element) else {
                throw TestResultsError.notJUnit(root: element)
            }
        }
        if element == "testsuite" && openCase == nil {
            suiteNames.append(attributes["name"] ?? "")
            return
        }
        if element == "testcase" && openCase == nil {
            openCase = (
                suite: attributes["classname"] ?? suiteNames.last ?? "",
                name: attributes["name"] ?? "",
                seconds: attributes["time"].flatMap(Double.init)
            )
            outcome = .passed
            caseChildDepth = 0
            inCaseProperties = false
            propertiesChildDepth = 0
            caseProperties = CaseDetailsBuilder()
            return
        }
        guard openCase != nil else { return }
        if inCaseProperties {
            propertiesChildDepth += 1
            if propertiesChildDepth == 1, element == "property" {
                caseProperties.add(name: attributes["name"], value: attributes["value"])
            }
            return
        }
        caseChildDepth += 1
        guard caseChildDepth == 1 else { return }
        switch element {
        case "failure", "error":
            openFailure = (message: attributes["message"] ?? "", text: "")
        case "skipped":
            outcome = .skipped(message: attributes["message"] ?? "")
        case "properties":
            inCaseProperties = true
            propertiesChildDepth = 0
        default:
            break
        }
    }

    mutating func foundCharacters(_ string: String) {
        openFailure?.text += string
    }

    mutating func didEndElement(_ element: String) {
        if openCase == nil {
            if element == "testsuite" {
                suiteNames.removeLast()
            }
            return
        }
        if element == "testcase" && caseChildDepth == 0 && !inCaseProperties {
            if let testCase = openCase {
                cases.append(
                    TestResults.TestCase(
                        suite: testCase.suite, name: testCase.name, seconds: testCase.seconds,
                        outcome: outcome, details: caseProperties.build()))
            }
            openCase = nil
            caseProperties = CaseDetailsBuilder()
            return
        }
        if inCaseProperties {
            if propertiesChildDepth == 0 {
                inCaseProperties = false
                caseChildDepth -= 1
            } else {
                propertiesChildDepth -= 1
            }
            return
        }
        if caseChildDepth == 1, element == "failure" || element == "error" {
            if let failure = openFailure {
                outcome = .failed(
                    message: failure.message,
                    details: failure.text.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            openFailure = nil
        }
        caseChildDepth -= 1
    }
}

private struct CaseDetailsBuilder {
    private static let titleKey = "covane.title"
    private static let noteKey = "covane.note"
    private static let detailPrefix = "covane.detail."
    private static let linkPrefix = "covane.link."

    private var title: String?
    private var notes: [String] = []
    private var entries: [TestResults.CaseDetails.Entry] = []
    private var links: [TestResults.CaseDetails.Link] = []

    mutating func add(name: String?, value: String?) {
        guard let name, let rawValue = value else { return }
        let trimmedValue = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedValue.isEmpty else { return }

        if name == Self.titleKey {
            if title == nil {
                title = trimmedValue
            }
        } else if name == Self.noteKey {
            notes.append(trimmedValue)
        } else if name.hasPrefix(Self.detailPrefix) {
            let label = String(name.dropFirst(Self.detailPrefix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty else { return }
            entries.append(.init(label: label, value: trimmedValue))
        } else if name.hasPrefix(Self.linkPrefix) {
            let label = String(name.dropFirst(Self.linkPrefix.count))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty, TestResults.CaseDetails.isSafeHTTPSURL(trimmedValue) else {
                return
            }
            links.append(.init(label: label, url: trimmedValue))
        }
    }

    func build() -> TestResults.CaseDetails? {
        let details = TestResults.CaseDetails(
            title: title, notes: notes, entries: entries, links: links)
        return details.isEmpty ? nil : details
    }
}

/// Receives events from the XML parser without depending on a platform XML framework.
protocol XMLDocumentReader {
    mutating func didStartElement(_ element: String, attributes: [String: String]) throws
    mutating func foundCharacters(_ string: String)
    mutating func didEndElement(_ element: String)
}

/// Minimal, zero-dependency XML parser. Tracks 1-based line and
/// column numbers and validates tag nesting, attributes, comments, CDATA, and entities.
struct XMLDocumentParser {
    private static let utf8BOM = "\u{FEFF}"
    private static let cdataStart = "<![CDATA["
    private static let cdataEnd = "]]>"
    private static let maxEntityLength = 16

    private let scalars: String.UnicodeScalarView
    private var index: String.UnicodeScalarView.Index
    private var line = 1
    private var column = 1

    init(xml: String) {
        let content = xml.hasPrefix(Self.utf8BOM) ? String(xml.dropFirst()) : xml
        self.scalars = content.unicodeScalars
        self.index = self.scalars.startIndex
    }

    mutating func parse(into reader: inout some XMLDocumentReader) throws {
        guard scalars.allSatisfy(Self.isXMLCharacter) else { throw malformedError() }
        var elementStack: [String] = []
        var sawRoot = false

        while let current = peek() {
            if current == "<" {
                if starts(with: "<!--") {
                    try skipComment()
                } else if starts(with: Self.cdataStart) {
                    guard !elementStack.isEmpty else { throw malformedError() }
                    let text = try readCDATA()
                    reader.foundCharacters(text)
                } else if starts(with: "<?") {
                    try skipProcessingInstruction()
                } else if starts(with: "<!DOCTYPE") {
                    guard !sawRoot else { throw malformedError() }
                    try skipDoctype()
                } else if starts(with: "</") {
                    try parseEndTag(stack: &elementStack, into: &reader)
                } else {
                    if sawRoot && elementStack.isEmpty {
                        throw malformedError()
                    }
                    sawRoot = true
                    try parseStartTag(stack: &elementStack, into: &reader)
                }
            } else {
                if elementStack.isEmpty {
                    skipWhitespace()
                    guard peek() == nil || peek() == "<" else { throw malformedError() }
                } else {
                    reader.foundCharacters(try readText())
                }
            }
        }

        guard sawRoot, elementStack.isEmpty else {
            throw malformedError()
        }
    }

    private mutating func parseStartTag(
        stack: inout [String], into reader: inout some XMLDocumentReader
    ) throws {
        advance()  // '<'
        let name = try readName()
        var attributes: [String: String] = [:]

        while true {
            let hadWhitespace = skipWhitespace()
            if starts(with: "/>") {
                advance(by: 2)
                try reader.didStartElement(name, attributes: attributes)
                reader.didEndElement(name)
                return
            }
            if peek() == ">" {
                advance()
                stack.append(name)
                try reader.didStartElement(name, attributes: attributes)
                return
            }
            guard hadWhitespace else { throw malformedError() }
            let attrName = try readName()
            guard attributes[attrName] == nil else { throw malformedError() }
            skipWhitespace()
            guard peek() == "=" else { throw malformedError() }
            advance()
            skipWhitespace()
            attributes[attrName] = try readAttributeValue()
        }
    }

    private mutating func parseEndTag(
        stack: inout [String], into reader: inout some XMLDocumentReader
    ) throws {
        let errorLine = line
        let errorColumn = column
        advance(by: 2)  // '</'
        let name = try readName()
        skipWhitespace()
        guard peek() == ">", stack.last == name else {
            throw TestResultsError.malformedXML(line: errorLine, column: errorColumn)
        }
        advance()
        stack.removeLast()
        reader.didEndElement(name)
    }

    private mutating func readName() throws -> String {
        var result = ""
        while let scalar = peek(), Self.isNameScalar(scalar, isFirst: result.isEmpty) {
            result.unicodeScalars.append(scalar)
            advance()
        }
        guard !result.isEmpty else { throw malformedError() }
        return result
    }

    private mutating func readAttributeValue() throws -> String {
        guard let quote = peek(), quote == "\"" || quote == "'" else {
            throw malformedError()
        }
        advance()
        var result = ""
        while let scalar = peek() {
            if scalar == quote {
                advance()
                return result
            }
            if scalar == "<" {
                throw malformedError()
            }
            if scalar == "&" {
                result.unicodeScalars.append(try readEntity())
            } else {
                result.unicodeScalars.append(scalar)
                advance()
            }
        }
        throw malformedError()
    }

    private mutating func readText() throws -> String {
        var result = ""
        while let scalar = peek(), scalar != "<" {
            guard !starts(with: Self.cdataEnd) else { throw malformedError() }
            if scalar == "&" {
                result.unicodeScalars.append(try readEntity())
            } else {
                result.unicodeScalars.append(scalar)
                advance()
            }
        }
        return result
    }

    private mutating func readEntity() throws -> UnicodeScalar {
        advance()  // '&'
        var entity = ""
        while let scalar = peek(), scalar != ";" {
            if scalar == "<" || scalar == "&" || entity.count > Self.maxEntityLength {
                throw malformedError()
            }
            entity.unicodeScalars.append(scalar)
            advance()
        }
        guard peek() == ";" else { throw malformedError() }
        advance()

        switch entity {
        case "amp": return "&"
        case "lt": return "<"
        case "gt": return ">"
        case "quot": return "\""
        case "apos": return "'"
        default:
            if entity.hasPrefix("#x") {
                let digits = entity.dropFirst(2)
                guard digits.allSatisfy({ $0.isASCII && $0.isHexDigit }),
                    let code = UInt32(digits, radix: 16),
                    let scalar = UnicodeScalar(code), Self.isXMLCharacter(scalar)
                else { throw malformedError() }
                return scalar
            }
            if entity.hasPrefix("#") {
                let digits = entity.dropFirst()
                guard digits.allSatisfy({ $0.isASCII && $0.isNumber }),
                    let code = UInt32(digits, radix: 10),
                    let scalar = UnicodeScalar(code), Self.isXMLCharacter(scalar)
                else { throw malformedError() }
                return scalar
            }
            throw malformedError()
        }
    }

    private mutating func readCDATA() throws -> String {
        advance(by: Self.cdataStart.unicodeScalars.count)
        var result = ""
        while peek() != nil {
            if starts(with: Self.cdataEnd) {
                advance(by: Self.cdataEnd.unicodeScalars.count)
                return result
            }
            if let scalar = peek() {
                result.unicodeScalars.append(scalar)
                advance()
            }
        }
        throw malformedError()
    }

    private mutating func skipComment() throws {
        advance(by: 4)  // '<!--'
        while peek() != nil {
            if starts(with: "-->") {
                advance(by: 3)
                return
            }
            // XML forbids double hyphens anywhere in a comment body.
            guard !starts(with: "--") else { throw malformedError() }
            advance()
        }
        throw malformedError()
    }

    private mutating func skipProcessingInstruction() throws {
        let start = index
        advance(by: 2)  // '<?'
        let target = try readName()
        let hadWhitespace = skipWhitespace()
        guard hadWhitespace || starts(with: "?>") else { throw malformedError() }
        while peek() != nil {
            if starts(with: "?>") {
                advance(by: 2)
                if target.lowercased() == "xml" {
                    guard target == "xml", start == scalars.startIndex,
                        Self.isXMLDeclaration(String(scalars[start..<index]))
                    else { throw malformedError() }
                }
                return
            }
            advance()
        }
        throw malformedError()
    }

    private static func isXMLDeclaration(_ declaration: String) -> Bool {
        // XML declarations require version first, then optional encoding and standalone.
        let space = #"[ \t\r\n]"#
        let equals = space + "*=" + space + "*"
        let version = space + #"+version"# + equals + #"(?:"1\.[0-9]+"|'1\.[0-9]+')"#
        let encoding =
            space + #"+encoding"# + equals
            + #"(?:"[A-Za-z][A-Za-z0-9._-]*"|'[A-Za-z][A-Za-z0-9._-]*')"#
        let standalone = space + #"+standalone"# + equals + #"(?:"(?:yes|no)"|'(?:yes|no)')"#
        let pattern =
            #"^<\?xml"# + version + "(?:" + encoding + ")?(?:" + standalone + ")?" + space
            + #"*\?>$"#
        return declaration.range(of: pattern, options: .regularExpression) != nil
    }

    private mutating func skipDoctype() throws {
        advance(by: 2)  // '<!'
        var bracketDepth = 0
        while let scalar = peek() {
            if scalar == "[" {
                bracketDepth += 1
            } else if scalar == "]" {
                bracketDepth = max(0, bracketDepth - 1)
            } else if scalar == ">", bracketDepth == 0 {
                advance()
                return
            }
            advance()
        }
        throw malformedError()
    }

    @discardableResult
    private mutating func skipWhitespace() -> Bool {
        var skipped = false
        while let scalar = peek(), [" ", "\t", "\r", "\n"].contains(scalar) {
            advance()
            skipped = true
        }
        return skipped
    }

    /// XML 1.0 permits only these Unicode scalar ranges, including in character references.
    private static func isXMLCharacter(_ scalar: UnicodeScalar) -> Bool {
        switch scalar.value {
        case 0x9, 0xA, 0xD, 0x20...0xD7FF, 0xE000...0xFFFD, 0x10000...0x10FFFF: true
        default: false
        }
    }

    // XML 1.0 NameStartChar also applies to each part of a namespace-qualified name.
    static func isNameStart(_ scalar: UnicodeScalar) -> Bool {
        switch scalar.value {
        case 0x3A, 0x41...0x5A, 0x5F, 0x61...0x7A, 0xC0...0xD6, 0xD8...0xF6,
            0xF8...0x2FF, 0x370...0x37D, 0x37F...0x1FFF, 0x200C...0x200D, 0x2070...0x218F,
            0x2C00...0x2FEF, 0x3001...0xD7FF, 0xF900...0xFDCF, 0xFDF0...0xFFFD,
            0x10000...0xEFFFF:
            true
        default: false
        }
    }

    private static func isNameScalar(_ scalar: UnicodeScalar, isFirst: Bool) -> Bool {
        if isNameStart(scalar) { return true }
        guard !isFirst else { return false }
        return switch scalar.value {
        case 0x2D, 0x2E, 0x30...0x39, 0xB7, 0x0300...0x036F, 0x203F...0x2040: true
        default: false
        }
    }

    private func peek() -> UnicodeScalar? {
        index < scalars.endIndex ? scalars[index] : nil
    }

    private func starts(with prefix: String) -> Bool {
        scalars[index...].starts(with: prefix.unicodeScalars)
    }

    private mutating func advance(by count: Int = 1) {
        for _ in 0..<count where index < scalars.endIndex {
            if scalars[index] == "\n" {
                line += 1
                column = 1
            } else {
                column += 1
            }
            index = scalars.index(after: index)
        }
    }

    private func malformedError() -> TestResultsError {
        .malformedXML(line: line, column: column)
    }
}
