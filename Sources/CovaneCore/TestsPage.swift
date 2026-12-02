import Foundation

/// The run's test results: failures first, open, with their messages, then every
/// suite folded, listing its cases. Readable with scripts off; it has none.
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
        """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>Tests · \(escapingHTML(title))</title>
        <link rel="stylesheet" href="\(SiteStylesheet.fileName)">
        </head>
        <body class="tests-page">
        <header class="page-header">
        \(SiteHeader(title: title, currentTab: .tests, hasTestsPage: true, rootPath: "", run: run).html)
        \(headlineMarkup)
        </header>
        <main>
        \(failuresMarkup)\(suitesMarkup)
        </main>
        </body>
        </html>

        """
    }

    private var headlineMarkup: String {
        let counts = results.counts
        return #"<p class="totals">"#
            + "\(counts.totalText): \(groupingDigits(counts.passed)) passed, "
            + "\(groupingDigits(counts.failed)) failed, \(groupingDigits(counts.skipped)) skipped</p>"
    }

    /// Empty when nothing failed.
    private var failuresMarkup: String {
        let failures = results.cases.enumerated().compactMap { index, testCase -> String? in
            guard case .failed(let message, let details) = testCase.outcome else { return nil }
            let detailsMarkup = details.isEmpty ? "" : "<pre>\(escapingHTML(details))</pre>"
            return #"<article class="failure" id="\#(Self.failureID(at: index))"><h3>"#
                + "\(escapingHTML(testCase.suite)) · \(escapingHTML(testCase.name))</h3>"
                + "<p>\(escapingHTML(message))</p>\(detailsMarkup)</article>"
        }
        guard !failures.isEmpty else { return "" }
        return #"<section class="failures"><h2>Failures</h2>"# + failures.joined() + "</section>\n"
    }

    /// One folded block per suite, in the order suites first appear; a suite with a
    /// failure starts open.
    private var suitesMarkup: String {
        var order: [String] = []
        var casesBySuite: [String: [(index: Int, testCase: TestResults.TestCase)]] = [:]
        for (index, testCase) in results.cases.enumerated() {
            if casesBySuite[testCase.suite] == nil {
                order.append(testCase.suite)
            }
            casesBySuite[testCase.suite, default: []].append((index, testCase))
        }
        return order.map { suite in
            let cases = casesBySuite[suite] ?? []
            let hasFailure = cases.contains {
                if case .failed = $0.testCase.outcome { true } else { false }
            }
            return #"<details class="suite""# + (hasFailure ? " open" : "")
                + "><summary>\(escapingHTML(suite)) <span class=\"count\">\(cases.count)</span>"
                + "</summary><ul>" + cases.map(Self.caseMarkup).joined() + "</ul></details>"
        }.joined(separator: "\n")
    }

    /// Names a failure by its position among all cases, so the list entry can link to it.
    private static func failureID(at index: Int) -> String {
        "failure-\(index)"
    }

    private static func caseMarkup(index: Int, testCase: TestResults.TestCase) -> String {
        let name = escapingHTML(testCase.name)
        switch testCase.outcome {
        case .passed:
            return #"<li class="passed">\#(name)\#(timeMarkup(testCase.seconds))</li>"#
        case .failed:
            let link = ##"<a href="#\##(failureID(at: index))">\##(name)</a>"##
            return #"<li class="failed">\#(link)\#(timeMarkup(testCase.seconds))</li>"#
        case .skipped(let message):
            let reason =
                message.isEmpty ? "" : #" <span class="reason">\#(escapingHTML(message))</span>"#
            return #"<li class="skipped">\#(name)\#(reason)</li>"#
        }
    }

    /// Under a second in whole milliseconds, longer in seconds with two decimals.
    private static func timeMarkup(_ seconds: Double?) -> String {
        guard let seconds else { return "" }
        let text =
            seconds < 1
            ? "\(Int((seconds * millisecondsPerSecond).rounded())) ms"
            : String(format: "%.2f s", seconds)
        return #" <span class="time">\#(text)</span>"#
    }

    private static let millisecondsPerSecond = 1000.0
}
