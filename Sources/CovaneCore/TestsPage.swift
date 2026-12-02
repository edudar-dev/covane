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
        \(results.cases.isEmpty ? "<p>No test results are available for this run.</p>" : "")
        \(cardsMarkup)\(filtersMarkup)\(failuresMarkup)\(suitesMarkup)
        </main>
        <script>\(Self.filterScript)</script>
        </body>
        </html>

        """
    }

    private var cardsMarkup: String {
        let cards = results.groups.map { Self.card(label: $0.label ?? "Tests", counts: $0.counts) }
        return #"<div class="cards test-cards">"#
            + (cards + [Self.card(label: "All groups", counts: results.counts)]).joined() + "</div>"
    }

    private static func card(label: String, counts: TestCounts) -> String {
        let style = counts.failed > 0 ? "down" : "up"
        return #"<section class="card"><h2>"# + escapingHTML(label) + "</h2>"
            + #"<p class="value change \#(style)">\#(groupingDigits(counts.total))</p>"#
            + #"<p class="detail">\#(counts.passed) passed · \#(counts.failed) failed · \#(counts.skipped) skipped</p></section>"#
    }

    private var filtersMarkup: String {
        let groups = results.groups.enumerated().map { index, group in
            #"<button type="button" data-group-filter="\#(index)" aria-pressed="false">"#
                + escapingHTML(group.label ?? "Tests") + "</button>"
        }.joined()
        return
            #"<div class="test-filters" hidden><button type="button" data-group-filter="all" aria-pressed="true">All</button>"#
            + groups
            + #"<button type="button" id="failed-only" aria-pressed="false">Failed only</button>"#
            + #"<input id="test-search" type="search" placeholder="Filter tests" aria-label="Filter tests"></div>"#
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

    private var headlineMarkup: String {
        let counts = results.counts
        return #"<p class="totals">"#
            + "\(counts.totalText): \(groupingDigits(counts.passed)) passed, "
            + "\(groupingDigits(counts.failed)) failed, \(groupingDigits(counts.skipped)) skipped</p>"
    }

    /// Empty when nothing failed.
    private var failuresMarkup: String {
        let failures = groupedCases.compactMap { group, index, testCase -> String? in
            guard case .failed(let message, let details) = testCase.outcome else { return nil }
            let detailsMarkup = details.isEmpty ? "" : "<pre>\(escapingHTML(details))</pre>"
            return
                #"<div data-test-group="\#(group)" data-outcome="failed"><article class="failure" id="\#(Self.failureID(at: index))"><h3>"#
                + "\(escapingHTML(testCase.suite)) · \(escapingHTML(testCase.name))</h3>"
                + "<p>\(escapingHTML(message))</p>\(detailsMarkup)</article></div>"
        }
        guard !failures.isEmpty else { return "" }
        return #"<section class="failures"><h2>Failures</h2>"# + failures.joined() + "</section>\n"
    }

    /// One folded block per suite, in the order suites first appear; a suite with a
    /// failure starts open.
    private var suitesMarkup: String {
        results.groups.enumerated().map { index, group in
            #"<section class="test-group" data-test-group="\#(index)"><h2>"#
                + escapingHTML(group.label ?? "Tests") + "</h2>"
                + suitesMarkup(
                    cases: groupedCases.filter { $0.group == index }.map { ($0.index, $0.testCase) }
                )
                + "</section>"
        }.joined(separator: "\n")
    }

    private func suitesMarkup(cases: [(index: Int, testCase: TestResults.TestCase)]) -> String {
        var order: [String] = []
        var casesBySuite: [String: [(index: Int, testCase: TestResults.TestCase)]] = [:]
        for (index, testCase) in cases {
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

    private static let filterScript = """
        (() => {
          const controls = document.querySelector('.test-filters');
          controls.hidden = false;
          const search = document.querySelector('#test-search');
          const failed = document.querySelector('#failed-only');
          const buttons = [...controls.querySelectorAll('[data-group-filter]')];
          let selected = 'all';
          const apply = () => {
            const query = search.value.trim().toLocaleLowerCase();
            const failuresOnly = failed.getAttribute('aria-pressed') === 'true';
            document.querySelectorAll('[data-test-group]').forEach(section => {
              const groupMatches = selected === 'all' || section.dataset.testGroup === selected;
              if (section.classList.contains('test-group')) {
                section.querySelectorAll('.suite').forEach(suite => {
                  const suiteName = suite.querySelector('summary').textContent;
                  const cases = [...suite.querySelectorAll('li')];
                  cases.forEach(row => {
                    row.hidden = (failuresOnly && !row.classList.contains('failed')) ||
                      !(suiteName + ' ' + row.textContent).toLocaleLowerCase().includes(query);
                  });
                  suite.hidden = cases.every(row => row.hidden);
                  if (query || failuresOnly) suite.open = !suite.hidden;
                });
                section.hidden = !groupMatches || [...section.querySelectorAll('.suite')].every(suite => suite.hidden);
              } else {
                section.hidden = !groupMatches || !section.textContent.toLocaleLowerCase().includes(query);
              }
            });
            const failures = document.querySelector('.failures');
            if (failures) failures.hidden = [...failures.querySelectorAll('[data-test-group]')].every(row => row.hidden);
          };
          buttons.forEach(button => button.addEventListener('click', () => {
            selected = button.dataset.groupFilter;
            buttons.forEach(other => other.setAttribute('aria-pressed', String(other === button)));
            apply();
          }));
          failed.addEventListener('click', () => {
            failed.setAttribute('aria-pressed', String(failed.getAttribute('aria-pressed') !== 'true'));
            apply();
          });
          search.addEventListener('input', apply);
        })();
        """

    private static let millisecondsPerSecond = 1000.0
}
