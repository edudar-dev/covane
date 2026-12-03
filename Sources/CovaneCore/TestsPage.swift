import Foundation

/// The run's test results: failures first, open, with their messages, then every
/// suite folded, listing its cases. Filters enhance content readable with scripts off.
public struct TestsPage: Sendable {
    /// Beside the index, which links it from its headline.
    public static let sitePath = "tests.html"

    private let run: ReportHeader
    private let title: String
    private let results: TestResults

    /// - Parameters:
    ///   - title: the site's name, shown as given in the page's title.
    ///   - run: shared commit, subject and optional History destination.
    public init(title: String, results: TestResults, run: ReportHeader = ReportHeader()) {
        self.run = run
        self.title = title
        self.results = results
    }

    public var html: String {
        let header = SiteHeader(
            title: title, currentTab: .tests, hasTestsPage: true, rootPath: "", run: run)
        let indexedCases = groupedCases
        let failures = Self.failureValues(from: indexedCases)
        return TemplateRenderer.embedded.renderEmbedded(
            "tests",
            with: [
                "pageTitle": .string("Tests · \(title)"),
                "stylesheetHref": .string(SiteStylesheet.fileName),
                "bodyClass": .string("tests-page"),
                "header": header.templateValue,
                "scripts": .array([.string(EmbeddedWebAssets.Scripts.testsFilter)]),
                "isEmpty": .bool(results.cases.isEmpty),
                "cards": .array(cardValues),
                "filterGroups": .array(filterGroupValues),
                "hasFailures": .bool(!failures.isEmpty),
                "failures": .array(failures),
                "groups": .array(groupValues(from: indexedCases)),
            ]
        )
    }

    private var cardValues: [TemplateValue] {
        let groupCards = results.groups.map {
            Self.cardValue(label: $0.label ?? "Tests", counts: $0.counts)
        }
        return groupCards + [Self.cardValue(label: "All groups", counts: results.counts)]
    }

    private static func cardValue(label: String, counts: TestCounts) -> TemplateValue {
        .object([
            "label": .string(label),
            "style": .string(counts.failed > 0 ? "down" : "up"),
            "total": .string(groupingDigits(counts.total)),
            "passed": .string("\(counts.passed)"),
            "failed": .string("\(counts.failed)"),
            "skipped": .string("\(counts.skipped)"),
        ])
    }

    private var filterGroupValues: [TemplateValue] {
        results.groups.enumerated().map { index, group in
            .object([
                "index": .string("\(index)"),
                "label": .string(group.label ?? "Tests"),
            ])
        }
    }

    private var groupedCases: [(group: Int, index: Int, testCase: TestResults.TestCase)] {
        var index = 0
        return results.groups.enumerated().flatMap { group, results in
            results.cases.map { testCase in
                defer { index += 1 }
                return (group, index, testCase)
            }
        }
    }

    /// Empty when nothing failed.
    private static func failureValues(
        from indexedCases: [(group: Int, index: Int, testCase: TestResults.TestCase)]
    ) -> [TemplateValue] {
        indexedCases.compactMap { group, index, testCase in
            guard case .failed(let message, let details) = testCase.outcome else { return nil }
            return .object([
                "groupIndex": .string("\(group)"),
                "id": .string(failureID(at: index)),
                "suite": .string(testCase.suite),
                "name": .string(testCase.name),
                "message": .string(message),
                "details": .string(details),
            ])
        }
    }

    /// One folded block per suite, in the order suites first appear; a suite with a
    /// failure starts open.
    private func groupValues(
        from indexedCases: [(group: Int, index: Int, testCase: TestResults.TestCase)]
    ) -> [TemplateValue] {
        results.groups.enumerated().map { index, group in
            let groupCases = indexedCases.filter { $0.group == index }.map {
                ($0.index, $0.testCase)
            }
            return .object([
                "index": .string("\(index)"),
                "label": .string(group.label ?? "Tests"),
                "suites": .array(Self.suiteValues(from: groupCases)),
            ])
        }
    }

    private static func suiteValues(
        from cases: [(index: Int, testCase: TestResults.TestCase)]
    ) -> [TemplateValue] {
        var order: [String] = []
        var casesBySuite: [String: [(index: Int, testCase: TestResults.TestCase)]] = [:]
        for (index, testCase) in cases {
            if casesBySuite[testCase.suite] == nil {
                order.append(testCase.suite)
            }
            casesBySuite[testCase.suite, default: []].append((index, testCase))
        }
        return order.map { suite in
            let suiteCases = casesBySuite[suite] ?? []
            let hasFailure = suiteCases.contains {
                if case .failed = $0.testCase.outcome { true } else { false }
            }
            return .object([
                "name": .string(suite),
                "count": .string("\(suiteCases.count)"),
                "hasFailure": .bool(hasFailure),
                "cases": .array(suiteCases.map(caseValue)),
            ])
        }
    }

    /// Names a failure by its position among all cases, so the list entry can link to it.
    private static func failureID(at index: Int) -> String {
        "failure-\(index)"
    }

    private static func caseValue(index: Int, testCase: TestResults.TestCase) -> TemplateValue {
        switch testCase.outcome {
        case .passed:
            return .object([
                "outcomeClass": .string("passed"),
                "name": .string(testCase.name),
                "failureID": .bool(false),
                "time": formattedTime(testCase.seconds).map(TemplateValue.string) ?? .bool(false),
                "reason": .bool(false),
            ])
        case .failed:
            return .object([
                "outcomeClass": .string("failed"),
                "name": .string(testCase.name),
                "failureID": .string(failureID(at: index)),
                "time": formattedTime(testCase.seconds).map(TemplateValue.string) ?? .bool(false),
                "reason": .bool(false),
            ])
        case .skipped(let message):
            return .object([
                "outcomeClass": .string("skipped"),
                "name": .string(testCase.name),
                "failureID": .bool(false),
                "time": .bool(false),
                "reason": .string(message),
            ])
        }
    }

    /// Under a second in whole milliseconds, longer in seconds with two decimals.
    private static func formattedTime(_ seconds: Double?) -> String? {
        guard let seconds else { return nil }
        return seconds < 1
            ? "\(Int((seconds * millisecondsPerSecond).rounded())) ms"
            : String(format: "%.2f s", seconds)
    }

    private static let millisecondsPerSecond = 1000.0
}
