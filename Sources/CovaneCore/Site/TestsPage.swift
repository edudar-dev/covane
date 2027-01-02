import Foundation

/// The run's test results: failure details first, then expandable packages and suites.
/// Filters enhance content readable with scripts off.
public struct TestsPage: Sendable {
    /// Beside the index, which links it from its headline.
    public static let sitePath = "tests.html"

    private let run: ReportHeader
    private let title: String
    private let results: TestResults
    private let baseline: RunTotals?
    private let timing: TestTiming?
    private let missingResultsReason: String?

    /// - Parameters:
    ///   - title: the site's name, shown as given in the page's title.
    ///   - baseline: an earlier run's totals; group cards then show count deltas.
    ///   - run: shared commit, subject and optional History destination.
    ///   - missingResultsReason: why there are no results; shown only when there are none.
    public init(
        title: String, results: TestResults, baseline: RunTotals? = nil,
        run: ReportHeader = ReportHeader(), timing: TestTiming? = nil,
        missingResultsReason: String? = nil
    ) {
        self.run = run
        self.title = title
        self.results = results
        self.baseline = baseline
        self.timing = timing
        self.missingResultsReason = missingResultsReason
    }

    public var html: String {
        let header = SiteHeader(
            title: title, currentTab: .tests, hasTestsPage: true, rootPath: "", run: run)
        let indexedCases = groupedCases
        let failures = Self.failureValues(from: indexedCases)
        return TemplateRenderer.embedded.renderEmbeddedPage(
            "tests",
            with: [
                "pageTitle": .string(header.pageTitle),
                "stylesheetHref": .string(SiteStylesheet.fileName),
                "bodyClass": .string("tests-page"),
                "header": header.templateValue,
                "scripts": .array(scripts.map(TemplateValue.string)),
                "notLatestNotice": run.notLatestNoticeValue,
                "isEmpty": .bool(results.cases.isEmpty),
                "emptyReason": .string(missingResultsReason ?? Self.noCasesReason),
                "cards": .array(cardValues(from: indexedCases)),
                "filterGroups": .array(filterGroupValues),
                "hasFailures": .bool(!failures.isEmpty),
                "failures": .array(failures),
                "groups": .array(groupValues(from: indexedCases)),
            ]
        )
    }

    /// An empty run has no rail to fit and no rows to reach. Revealing a row relies on the
    /// filters already listening.
    private var scripts: [String] {
        var result = [EmbeddedWebAssets.Scripts.testsFilter]
        if !results.cases.isEmpty {
            result.append(EmbeddedWebAssets.Scripts.testsRailFit)
            result.append(EmbeddedWebAssets.Scripts.testsReveal)
        }
        if run.latestRunPath != nil {
            result.append(EmbeddedWebAssets.Scripts.notLatestNotice)
        }
        return result
    }

    private static let noCasesReason = "The run reported no test cases."

    private func cardValues(from indexedCases: [GroupedCase]) -> [TemplateValue] {
        let groupCards = results.groups.enumerated().map { index, group in
            let baselineGroup = baseline?.testGroups?.first { $0.label == group.label }
            return Self.cardValue(
                label: group.label ?? "Tests", groupIndex: "\(index)",
                cases: Self.cases(inGroup: index, of: indexedCases),
                seconds: timing?.elapsedSeconds(for: group.label),
                hasBaseline: baseline != nil,
                baselineCount: baselineGroup?.counts.total,
                baselineSeconds: baselineGroup?.elapsedSeconds)
        }
        return [
            Self.cardValue(
                label: "All groups", groupIndex: "all",
                cases: indexedCases.map { ($0.index, $0.testCase) },
                seconds: timing?.elapsedSeconds,
                hasBaseline: baseline != nil,
                baselineCount: baseline?.tests?.total,
                baselineSeconds: baseline?.elapsedTestSeconds)
        ] + groupCards
    }

    private static func cardValue(
        label: String, groupIndex: String, cases: [IndexedCase], seconds: Double?,
        hasBaseline: Bool, baselineCount: Int?, baselineSeconds: Double?
    ) -> TemplateValue {
        let counts = TestResults(cases: cases.map(\.testCase)).counts
        let isNew = hasBaseline && baselineCount == nil
        let countChange = baselineCount.flatMap { previous in
            previous == counts.total ? nil : countDeltaValue(counts.total - previous)
        }
        let duration = formattedTime(seconds)
        let durationChange: TemplateValue? =
            if let seconds, let baselineSeconds {
                durationDeltaValue(seconds - baselineSeconds)
            } else { nil }
        return .object([
            "label": .string(label),
            "groupIndex": .string(groupIndex),
            "allPassed": .bool(counts.total > 0 && counts.passed == counts.total),
            "total": .string(groupingDigits(counts.total)),
            "passed": .string(groupingDigits(counts.passed)),
            "failed": .string(groupingDigits(counts.failed)),
            "skipped": .string(groupingDigits(counts.skipped)),
            "duration": duration.map(durationFigureValue) ?? .bool(false),
            "isNew": .bool(isNew),
            "countChange": countChange ?? .bool(false),
            "durationChange": durationChange ?? .bool(false),
            "slowest": slowestValue(among: cases),
        ])
    }

    private static let slowestLimit = 5

    private static func slowestValue(among cases: [IndexedCase]) -> TemplateValue {
        let entries = slowestCases(among: cases).map { index, testCase, _, time in
            TemplateValue.object([
                "rowID": .string(rowID(at: index)),
                "time": .string(time),
                "name": .string(testCase.name),
                "suite": .string(testCase.suite),
            ])
        }
        return entries.isEmpty ? .bool(false) : .object(["entries": .array(entries)])
    }

    private typealias TimedCase = (
        index: Int, testCase: TestResults.TestCase, seconds: Double, time: String
    )

    /// Longest first; equal times by suite, name and position. Skipped cases did not run,
    /// and a time that is not a finite number cannot be ranked.
    private static func slowestCases(among cases: [IndexedCase]) -> [TimedCase] {
        let timed = cases.compactMap { index, testCase -> TimedCase? in
            if case .skipped = testCase.outcome { return nil }
            guard let seconds = testCase.seconds, seconds.isFinite,
                let time = formattedTime(seconds)
            else { return nil }
            return (index, testCase, seconds, time)
        }
        let ranked = timed.sorted {
            if $0.seconds != $1.seconds { return $0.seconds > $1.seconds }
            return tieOrder($0.testCase, at: $0.index) < tieOrder($1.testCase, at: $1.index)
        }
        return Array(ranked.prefix(slowestLimit))
    }

    /// The suite list's order: names regardless of case, then as written.
    private static func tieOrder(
        _ testCase: TestResults.TestCase, at index: Int
    ) -> (String, String, String, String, Int) {
        (
            testCase.suite.lowercased(), testCase.suite,
            testCase.name.lowercased(), testCase.name, index
        )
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
        let scaled = difference * tenthsPerSecond
        let rounded = scaled.isFinite ? scaled.rounded() / tenthsPerSecond : difference
        let style = rounded < 0 ? "up" : rounded > 0 ? "down" : "flat"
        let text =
            if rounded == 0 {
                "Unchanged"
            } else {
                String(format: "%.1f s %@", abs(rounded), rounded < 0 ? "faster" : "slower")
            }
        return .object([
            "style": .string(style),
            "text": .string(text),
            "comparison": .string(rounded == 0 ? "from baseline" : "than baseline"),
        ])
    }

    /// Each headline unit uses smaller typography while preserving the formatted time.
    private static func durationFigureValue(_ duration: String) -> TemplateValue {
        let parts = duration.split(separator: " ")
        let segments: [TemplateValue]
        if parts.count == 2, parts[1] == "s" || parts[1] == "ms" {
            segments = [
                .object(["figure": .string(String(parts[0])), "unit": .string(" " + parts[1])])
            ]
        } else {
            segments = parts.enumerated().map { index, part in
                .object([
                    "figure": .string((index == 0 ? "" : " ") + part.dropLast()),
                    "unit": .string(String(part.suffix(1))),
                ])
            }
        }
        return .object(["segments": .array(segments)])
    }

    private static let tenthsPerSecond = 10.0

    private var filterGroupValues: [TemplateValue] {
        results.groups.enumerated().map { index, group in
            let label = group.label ?? "Tests"
            return .object([
                "index": .string("\(index)"),
                "label": .string(label.prefix(1).uppercased() + label.dropFirst()),
            ])
        }
    }

    private typealias GroupedCase = (group: Int, index: Int, testCase: TestResults.TestCase)

    private var groupedCases: [GroupedCase] {
        Self.groupedCases(in: results)
    }

    private static func groupedCases(in results: TestResults) -> [GroupedCase] {
        var index = 0
        return results.groups.enumerated().flatMap { group, results in
            results.cases.map { testCase in
                defer { index += 1 }
                return (group, index, testCase)
            }
        }
    }

    /// Template values for failed test cases, shared with `UnavailablePage` so both pages
    /// render identical failure blocks (D8).
    static func failureValues(for results: TestResults) -> [TemplateValue] {
        failureValues(from: groupedCases(in: results))
    }

    private static func cases(inGroup group: Int, of cases: [GroupedCase]) -> [IndexedCase] {
        cases.filter { $0.group == group }.map { ($0.index, $0.testCase) }
    }

    /// Empty when nothing failed.
    private static func failureValues(
        from indexedCases: [GroupedCase]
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

    /// Packages precede suites, sorted alphabetically at each level. Open the failed
    /// paths or, in an all-passing run, one representative path in the first nonempty group.
    private func groupValues(from indexedCases: [GroupedCase]) -> [TemplateValue] {
        let counts = results.counts
        let representativeGroup =
            counts.passed == counts.total
            ? results.groups.firstIndex { !$0.cases.isEmpty } : nil
        return results.groups.enumerated().map { index, group in
            let root = Self.suiteTree(from: Self.cases(inGroup: index, of: indexedCases))
            if index == representativeGroup {
                root.sortedChildren.first?.openFirstPath()
            }
            return .object([
                "index": .string("\(index)"),
                "label": .string(group.label ?? "Tests"),
                "entries": .string(root.sortedChildren.map(Self.renderNode).joined()),
            ])
        }
    }

    private typealias IndexedCase = (index: Int, testCase: TestResults.TestCase)

    private final class SuiteNode {
        let name: String
        var cases: [IndexedCase] = []
        var children: [String: SuiteNode] = [:]
        private var isRepresentative = false

        func openFirstPath() {
            isRepresentative = true
            sortedChildren.first?.openFirstPath()
        }

        var startsOpen: Bool { isRepresentative || hasFailure }

        init(name: String) {
            self.name = name
        }

        func insert(segments: ArraySlice<String>, testCase: IndexedCase) {
            guard let head = segments.first else {
                cases.append(testCase)
                return
            }
            let child: SuiteNode
            if let existing = children[head] {
                child = existing
            } else {
                child = SuiteNode(name: head)
                children[head] = child
            }
            child.insert(segments: segments.dropFirst(), testCase: testCase)
        }

        var isPackage: Bool { !children.isEmpty }

        var totalCount: Int {
            cases.count + children.values.reduce(0) { $0 + $1.totalCount }
        }

        var hasFailure: Bool {
            TestsPage.hasAnyFailure(cases) || children.values.contains { $0.hasFailure }
        }

        var sortedChildren: [SuiteNode] {
            children.values.sorted {
                if $0.isPackage != $1.isPackage {
                    return $0.isPackage
                }
                return ($0.name.lowercased(), $0.name) < ($1.name.lowercased(), $1.name)
            }
        }

        var sortedCases: [IndexedCase] {
            cases.sorted {
                ($0.testCase.name.lowercased(), $0.testCase.name, $0.index)
                    < ($1.testCase.name.lowercased(), $1.testCase.name, $1.index)
            }
        }
    }

    /// Lowercase source file extensions so file-based JUnit classnames (such as
    /// Playwright's `rail-layout.spec.ts`) stay a single suite instead of nesting by dot.
    private static let fileExtensions: Set<String> = [
        "ts", "tsx", "mts", "cts",
        "js", "jsx", "mjs", "cjs",
        "py", "rb", "go", "rs",
        "swift", "kt", "java", "cs",
        "c", "cc", "cpp",
    ]

    private static func isFileSuite(_ suite: String) -> Bool {
        if suite.contains("/") || suite.contains("\\") {
            return true
        }
        guard let dot = suite.lastIndex(of: ".") else {
            return false
        }
        let ext = String(suite[suite.index(after: dot)...])
        return fileExtensions.contains(ext)
    }

    private static func suiteSegments(for suite: String) -> [String] {
        if suite.contains("::") {
            let parts = suite.components(separatedBy: "::")
            if parts.allSatisfy({ !$0.isEmpty }) {
                return parts
            }
        }
        if !isFileSuite(suite), suite.contains(".") {
            let parts = suite.components(separatedBy: ".")
            if parts.allSatisfy({ !$0.isEmpty }) {
                return parts
            }
        }
        return [suite]
    }

    private static func suiteTree(from cases: [IndexedCase]) -> SuiteNode {
        let root = SuiteNode(name: "")
        for indexedCase in cases {
            let segments = suiteSegments(for: indexedCase.testCase.suite)
            root.insert(segments: segments[...], testCase: indexedCase)
        }
        return root
    }

    private static func renderNode(_ node: SuiteNode) -> String {
        let childrenHTML = node.sortedChildren.map(renderNode).joined()
        return TemplateRenderer.embedded.renderEmbedded(
            "partials/test-suite-node",
            with: .object([
                "isPackage": .bool(node.isPackage),
                "name": .string(node.name),
                "count": .string(groupingDigits(node.totalCount)),
                "startsOpen": .bool(node.startsOpen),
                "hasCases": .bool(!node.cases.isEmpty),
                "cases": .array(node.sortedCases.map(caseValue)),
                "children": .string(childrenHTML),
            ]))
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

    /// Names a case's row in the suite list, by its position among all cases.
    private static func rowID(at index: Int) -> String {
        "test-\(index)"
    }

    private static func caseValue(index: Int, testCase: TestResults.TestCase) -> TemplateValue {
        let metadata = caseMetadataValue(testCase.details)
        switch testCase.outcome {
        case .passed:
            return .object([
                "outcomeClass": .string("passed"),
                "rowID": .string(rowID(at: index)),
                "name": .string(testCase.name),
                "failureID": .bool(false),
                "time": formattedTime(testCase.seconds).map(TemplateValue.string) ?? .bool(false),
                "reason": .bool(false),
                "details": metadata.details,
                "titleOnly": metadata.titleOnly,
            ])
        case .failed:
            return .object([
                "outcomeClass": .string("failed"),
                "rowID": .string(rowID(at: index)),
                "name": .string(testCase.name),
                "failureID": .string(failureID(at: index)),
                "time": formattedTime(testCase.seconds).map(TemplateValue.string) ?? .bool(false),
                "reason": .bool(false),
                "details": metadata.details,
                "titleOnly": metadata.titleOnly,
            ])
        case .skipped(let message):
            return .object([
                "outcomeClass": .string("skipped"),
                "rowID": .string(rowID(at: index)),
                "name": .string(testCase.name),
                "failureID": .bool(false),
                "time": .bool(false),
                "reason": .string(message),
                "details": metadata.details,
                "titleOnly": metadata.titleOnly,
            ])
        }
    }

    /// Filters links to `https://` URLs defensively even when cases were constructed in Swift (D3).
    /// Title-only cases (including when every link is rejected) render a plain subline instead of
    /// an empty disclosure.
    private static func caseMetadataValue(
        _ details: TestResults.CaseDetails?
    ) -> (details: TemplateValue, titleOnly: TemplateValue) {
        guard let details else { return (.bool(false), .bool(false)) }
        let safeLinks = details.links.filter { TestResults.CaseDetails.isSafeHTTPSURL($0.url) }
        let hasBody = !details.notes.isEmpty || !details.entries.isEmpty || !safeLinks.isEmpty
        guard hasBody else {
            return (.bool(false), details.title.map(TemplateValue.string) ?? .bool(false))
        }
        let cue =
            details.title
            ?? details.entries.first?.label
            ?? safeLinks.first?.label
            ?? "Notes"
        let value = TemplateValue.object([
            "cue": .string(cue),
            "notes": .array(details.notes.map(TemplateValue.string)),
            "hasEntries": .bool(!details.entries.isEmpty),
            "entries": .array(
                details.entries.map {
                    .object(["label": .string($0.label), "value": .string($0.value)])
                }),
            "hasLinks": .bool(!safeLinks.isEmpty),
            "links": .array(
                safeLinks.map {
                    .object(["label": .string($0.label), "url": .string($0.url)])
                }),
        ])
        return (value, .bool(false))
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
        guard seconds.rounded() < Double(Int.max) else {
            return String(format: "%.3g s", seconds)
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
