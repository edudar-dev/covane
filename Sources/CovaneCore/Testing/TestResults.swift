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

    public struct TestCase: Sendable, Equatable {
        /// The case's `classname`, or its suite's name when it has none.
        public let suite: String
        public let name: String
        /// Nil when the XML gives no time.
        public let seconds: Double?
        public let outcome: Outcome

        public init(suite: String, name: String, seconds: Double?, outcome: Outcome) {
            self.suite = suite
            self.name = name
            self.seconds = seconds
            self.outcome = outcome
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

    mutating func didStartElement(_ element: String, attributes: [String: String]) throws {
        if root == nil {
            root = element
            guard Self.roots.contains(element) else {
                throw TestResultsError.notJUnit(root: element)
            }
        }
        switch element {
        case "testsuite":
            suiteNames.append(attributes["name"] ?? "")
        case "testcase":
            openCase = (
                suite: attributes["classname"] ?? suiteNames.last ?? "",
                name: attributes["name"] ?? "",
                seconds: attributes["time"].flatMap(Double.init)
            )
            outcome = .passed
        case "failure",
            "error" where openCase != nil:
            openFailure = (message: attributes["message"] ?? "", text: "")
        case "skipped" where openCase != nil:
            outcome = .skipped(message: attributes["message"] ?? "")
        default:
            break
        }
    }

    mutating func foundCharacters(_ string: String) {
        openFailure?.text += string
    }

    mutating func didEndElement(_ element: String) {
        switch element {
        case "testsuite":
            suiteNames.removeLast()
        case "failure", "error":
            if let failure = openFailure {
                outcome = .failed(
                    message: failure.message,
                    details: failure.text.trimmingCharacters(in: .whitespacesAndNewlines))
            }
            openFailure = nil
        case "testcase":
            if let testCase = openCase {
                cases.append(
                    TestResults.TestCase(
                        suite: testCase.suite, name: testCase.name, seconds: testCase.seconds,
                        outcome: outcome))
            }
            openCase = nil
        default:
            break
        }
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
                    try skipSection(opening: "<!--", closing: "-->")
                } else if starts(with: Self.cdataStart) {
                    guard !elementStack.isEmpty else { throw malformedError() }
                    let text = try readCDATA()
                    reader.foundCharacters(text)
                } else if starts(with: "<?") {
                    try skipSection(opening: "<?", closing: "?>")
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
                let text = try readText()
                if elementStack.isEmpty {
                    let hasVisibleText = text.unicodeScalars.contains {
                        !CharacterSet.whitespacesAndNewlines.contains($0)
                    }
                    if hasVisibleText {
                        throw malformedError()
                    }
                } else {
                    reader.foundCharacters(text)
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
        while let scalar = peek(), isNameScalar(scalar, isFirst: result.isEmpty) {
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
                guard let code = UInt32(entity.dropFirst(2), radix: 16),
                    let scalar = UnicodeScalar(code), Self.isXMLCharacter(scalar)
                else { throw malformedError() }
                return scalar
            }
            if entity.hasPrefix("#") {
                guard let code = UInt32(entity.dropFirst(1), radix: 10),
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

    private mutating func skipSection(opening: String, closing: String) throws {
        advance(by: opening.unicodeScalars.count)
        while peek() != nil {
            if starts(with: closing) {
                advance(by: closing.unicodeScalars.count)
                return
            }
            advance()
        }
        throw malformedError()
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
        while let scalar = peek(), CharacterSet.whitespacesAndNewlines.contains(scalar) {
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

    private func isNameScalar(_ scalar: UnicodeScalar, isFirst: Bool) -> Bool {
        switch scalar {
        case "A"..."Z", "a"..."z", "_", ":":
            return true
        case _ where scalar.value >= 0x80:
            return true
        case "0"..."9", "-", ".":
            return !isFirst
        default:
            return false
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
