import Foundation

#if canImport(FoundationXML)
    import FoundationXML
#endif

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
        let reader = JUnitReader()
        let parser = XMLParser(data: junitXML)
        parser.delegate = reader
        let isWellFormed = parser.parse()
        // The reader aborts on a foreign root, which the parser reports as a failure too.
        if let root = reader.root, !JUnitReader.roots.contains(root) {
            throw TestResultsError.notJUnit(root: root)
        }
        guard isWellFormed, !reader.hasParseError else {
            throw TestResultsError.malformedXML(
                line: parser.lineNumber, column: parser.columnNumber)
        }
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

/// Collects cases as `XMLParser` walks the document. A case is passed unless a
/// `<failure>`, `<error>` or `<skipped>` inside it says otherwise; other elements, such
/// as `<system-out>`, are ignored.
private final class JUnitReader: NSObject, XMLParserDelegate {
    static let roots: Set = ["testsuites", "testsuite"]

    private(set) var root: String?
    private(set) var cases: [TestResults.TestCase] = []
    private(set) var hasParseError = false

    private var suiteNames: [String] = []
    private var openCase: (suite: String, name: String, seconds: Double?)?
    private var outcome = TestResults.Outcome.passed
    /// The `message` of the open `<failure>` or `<error>` and the text read so far.
    private var openFailure: (message: String, text: String)?

    func parser(
        _ parser: XMLParser, didStartElement element: String, namespaceURI: String?,
        qualifiedName: String?, attributes: [String: String] = [:]
    ) {
        if root == nil {
            root = element
            guard Self.roots.contains(element) else {
                parser.abortParsing()
                return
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

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        openFailure?.text += string
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        hasParseError = true
    }

    func parser(
        _ parser: XMLParser, didEndElement element: String, namespaceURI: String?,
        qualifiedName: String?
    ) {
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
