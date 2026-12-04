import Foundation

/// The run's test results: failures first, open, with their messages, then every
/// suite folded, listing its cases. Filters enhance content readable with scripts off.
public struct TestsPage: Sendable {
    /// Beside the index, which links it from its headline.
    public static let sitePath = "tests.html"

    private let run: ReportHeader
    private let title: String
    private let results: TestResults
    private let baseline: RunTotals?

    /// - Parameters:
    ///   - title: the site's name, shown as given in the page's title.
    ///   - baseline: an earlier run's totals; group cards then show count and duration deltas.
    ///   - run: shared commit, subject and optional History destination.
    public init(
        title: String, results: TestResults, baseline: RunTotals? = nil,
        run: ReportHeader = ReportHeader()
    ) {
        self.run = run
        self.title = title
        self.results = results
        self.baseline = baseline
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
        let groupCards = results.groups.map { group in
            let baselineGroup = baseline?.testGroups?.first { $0.label == group.label }
            return Self.cardValue(
                label: group.label ?? "Tests", counts: group.counts, seconds: group.seconds,
                hasBaseline: baseline != nil,
                baselineCount: baselineGroup?.counts.total,
                baselineSeconds: baselineGroup?.seconds)
        }
        let baselineTotalSeconds: Double? = baseline?.testGroups.flatMap { groups in
            let durations = groups.compactMap(\.seconds)
            return durations.isEmpty ? nil : durations.reduce(0, +)
        }
        return groupCards + [
            Self.cardValue(
                label: "All groups", counts: results.counts, seconds: results.seconds,
                hasBaseline: baseline != nil,
                baselineCount: baseline?.tests?.total,
                baselineSeconds: baselineTotalSeconds)
        ]
    }

    private static func cardValue(
        label: String, counts: TestCounts, seconds: Double?, hasBaseline: Bool,
        baselineCount: Int?, baselineSeconds: Double?
    ) -> TemplateValue {
        let isNew = hasBaseline && baselineCount == nil
        let countChange = baselineCount.map { countDeltaValue(counts.total - $0) }
        let duration = formattedTime(seconds)
        let durationChange: TemplateValue? =
            if let seconds, let baselineSeconds {
                durationDeltaValue(seconds - baselineSeconds)
            } else { nil }
        let meta: TemplateValue =
            if isNew || countChange != nil || duration != nil {
                .object([
                    "isNew": .bool(isNew),
                    "countChange": countChange ?? .bool(false),
                    "hasCountAndDuration": .bool((isNew || countChange != nil) && duration != nil),
                    "duration": duration.map(TemplateValue.string) ?? .bool(false),
                    "durationChange": durationChange ?? .bool(false),
                ])
            } else { .bool(false) }
        return .object([
            "label": .string(label),
            "style": .string(counts.failed > 0 ? "down" : "up"),
            "total": .string(groupingDigits(counts.total)),
            "passed": .string(groupingDigits(counts.passed)),
            "failed": .string(groupingDigits(counts.failed)),
            "skipped": .string(groupingDigits(counts.skipped)),
            "meta": meta,
        ])
    }

    private static func countDeltaValue(_ difference: Int) -> TemplateValue {
        let style = difference > 0 ? "up" : difference < 0 ? "down" : "flat"
        let sign = difference > 0 ? "+" : ""
        return .object([
            "style": .string(style),
            "text": .string("\(sign)\(groupingDigits(difference))"),
        ])
    }

    /// Faster is an improvement, so a fall is styled as `up`.
    private static func durationDeltaValue(_ difference: Double) -> TemplateValue {
        let rounded = (difference * tenthsPerSecond).rounded() / tenthsPerSecond
        let style = rounded < 0 ? "up" : rounded > 0 ? "down" : "flat"
        let text = rounded == 0 ? "0.0s" : String(format: "%+.1fs", rounded)
        return .object([
            "style": .string(style),
            "text": .string(text),
        ])
    }

    private static let tenthsPerSecond = 10.0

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

    /// One folded block per package or standalone suite, in the order they first appear;
    /// a package or suite with a failure starts open.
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
                "entries": .array(Self.entryValues(from: groupCases)),
            ])
        }
    }

    private enum EntryKey: Hashable {
        case package(String)
        case standaloneSuite(String)
    }

    private typealias IndexedCase = (index: Int, testCase: TestResults.TestCase)

    private struct PackageBucket {
        var order: [String] = []
        var cases: [String: [IndexedCase]] = [:]
    }

    private static func splitSuiteName(_ suite: String) -> (package: String?, suite: String) {
        for separator in ["::", "."] {
            if let range = suite.range(of: separator),
                range.lowerBound > suite.startIndex,
                range.upperBound < suite.endIndex
            {
                return (String(suite[..<range.lowerBound]), String(suite[range.upperBound...]))
            }
        }
        return (nil, suite)
    }

    private static func entryValues(from cases: [IndexedCase]) -> [TemplateValue] {
        var entryOrder: [EntryKey] = []
        var packageSuites: [String: PackageBucket] = [:]
        var standaloneCases: [String: [IndexedCase]] = [:]

        for (index, testCase) in cases {
            let (package, suiteName) = splitSuiteName(testCase.suite)
            if let package {
                if packageSuites[package] == nil {
                    entryOrder.append(.package(package))
                    packageSuites[package] = PackageBucket()
                }
                if packageSuites[package]?.cases[suiteName] == nil {
                    packageSuites[package]?.order.append(suiteName)
                }
                packageSuites[package]?.cases[suiteName, default: []].append((index, testCase))
            } else {
                if standaloneCases[suiteName] == nil {
                    entryOrder.append(.standaloneSuite(suiteName))
                }
                standaloneCases[suiteName, default: []].append((index, testCase))
            }
        }

        return entryOrder.map { entry in
            switch entry {
            case .package(let name):
                let bucket = packageSuites[name] ?? PackageBucket()
                let totalCount = bucket.order.reduce(0) { $0 + (bucket.cases[$1]?.count ?? 0) }
                let hasFailure = bucket.order.contains { suiteName in
                    hasAnyFailure(bucket.cases[suiteName] ?? [])
                }
                let suites = bucket.order.map { suiteName in
                    suiteTemplateValue(name: suiteName, cases: bucket.cases[suiteName] ?? [])
                }
                return .object([
                    "isPackage": .bool(true),
                    "name": .string(name),
                    "count": .string(groupingDigits(totalCount)),
                    "hasFailure": .bool(hasFailure),
                    "suites": .array(suites),
                ])
            case .standaloneSuite(let name):
                return suiteTemplateValue(name: name, cases: standaloneCases[name] ?? [])
            }
        }
    }

    private static func suiteTemplateValue(
        name: String,
        cases: [IndexedCase]
    ) -> TemplateValue {
        .object([
            "isPackage": .bool(false),
            "name": .string(name),
            "count": .string(groupingDigits(cases.count)),
            "hasFailure": .bool(hasAnyFailure(cases)),
            "cases": .array(cases.map(caseValue)),
        ])
    }

    private static func hasAnyFailure(_ cases: [IndexedCase]) -> Bool {
        cases.contains {
            if case .failed = $0.testCase.outcome { true } else { false }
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

    /// Under a second in whole milliseconds, under a minute in seconds with two decimals,
    /// under an hour as `Xm Ys`, and longer as `Xh Ym`.
    private static func formattedTime(_ seconds: Double?) -> String? {
        guard let seconds else { return nil }
        if seconds < 1 {
            return "\(Int((seconds * millisecondsPerSecond).rounded())) ms"
        }
        if seconds < Double(secondsPerMinute) {
            return String(format: "%.2f s", seconds)
        }
        let whole = Int(seconds.rounded())
        if whole < secondsPerHour {
            return "\(whole / secondsPerMinute)m \(whole % secondsPerMinute)s"
        }
        return "\(whole / secondsPerHour)h \((whole % secondsPerHour) / secondsPerMinute)m"
    }

    private static let millisecondsPerSecond = 1000.0
    private static let secondsPerMinute = 60
    private static let secondsPerHour = 3600
}
