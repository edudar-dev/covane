import Foundation

/// The site's front page: the run's headline and every module, each folding out its files.
public struct IndexPage: Sendable {
    public static let sitePath = "index.html"
    private let title: String
    private let modules: [ModuleTotals]
    private let tests: TestRun?
    private let commit: String?
    private let comparison: BaselineComparison?

    /// - Parameters:
    ///   - title: the site's name, shown as given in the page's title and heading.
    ///   - tests: the run's tests; nil leaves them out of the headline. With results, the
    ///     headline links the test results page beside this one.
    ///   - commit: the commit the report was built from, shown as given.
    ///   - baseline: an earlier run to compare with; with it, the table gets a change
    ///     column.
    public init(
        title: String, files: [FileTotals], tests: TestRun?, commit: String?,
        baseline: RunTotals? = nil
    ) {
        self.comparison = baseline.map(BaselineComparison.init)
        self.title = title
        self.modules = ModuleTotals.grouping(files)
        self.tests = tests
        self.commit = commit
    }

    public var html: String {
        """
        <!doctype html>
        <html lang="en">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>\(escapingHTML(title))</title>
        <link rel="stylesheet" href="\(SiteStylesheet.fileName)">
        </head>
        <body class="\(comparison == nil ? "index-page" : "index-page has-baseline")">
        <header class="page-header">
        \(SiteHeader(title: title, currentTab: .coverage, hasTestsPage: hasTestsPage, rootPath: "").html)
        \(headlineMarkup)
        </header>
        <main>
        <p class="legend"><span class="key high"></span>90% and up \
        <span class="key medium"></span>75% and up <span class="key low"></span>below 75%</p>
        <div class="toolbar" data-needs-script hidden>
        <input id="filter" type="search" placeholder="Filter files" aria-label="Filter files">
        </div>
        <div class="row columns" data-needs-script hidden>\
        <button type="button" data-sort="name" data-first="ascending">File</button><span class="bar"></span>\
        <button type="button" data-sort="percent" data-first="ascending">Lines</button>\
        \(comparison == nil ? "" : #"<span class="change">Change</span>"#)\
        <button type="button" data-sort="missed" data-first="descending">Missed</button>\
        <button type="button" data-sort="lines" data-first="descending">Total</button></div>
        <div class="modules">
        \(modules.map(moduleMarkup).joined(separator: "\n"))
        </div>
        </main>
        <script>\(Self.sortAndFilterScript)</script>
        </body>
        </html>

        """
    }

    private var hasTestsPage: Bool {
        if case .results = tests { true } else { false }
    }

    private var headlineMarkup: String {
        let total = LineSummary(adding: modules.map(\.lines))
        let totalChange =
            comparison.map { Self.changeSpan($0.changeOfTotal(now: total)) + " " } ?? ""
        var parts = [
            #"<span class="percent \#(total.tier.rawValue)">\#(total.percentText)</span> "#
                + totalChange
                + "\(groupingDigits(total.covered)) of \(groupingDigits(total.count)) lines"
        ]
        if let tests {
            let counts = tests.counts
            parts.append(
                "\(counts.totalText): \(groupingDigits(counts.passed)) passed, "
                    + "\(groupingDigits(counts.failed)) failed, \(groupingDigits(counts.skipped)) skipped"
            )
            if case .results = tests {
                parts.append(#"<a href="\#(TestsPage.sitePath)">Test results</a>"#)
            }
        }
        if let commit {
            parts.append("commit \(escapingHTML(commit))")
        }
        return #"<p class="totals">"# + parts.joined(separator: " · ") + "</p>"
    }

    /// Shows the controls, sorts modules and the files inside each by the clicked column
    /// (a second click reverses it), and filters files by path, opening the modules
    /// that still have matches. Without scripts the modules still fold out by hand.
    private static let sortAndFilterScript = """
        (() => {
          const list = document.querySelector(".modules");
          const modules = [...list.querySelectorAll("details.module")];
          const buttons = [...document.querySelectorAll("button[data-sort]")];
          const filter = document.getElementById("filter");
          document.querySelectorAll("[data-needs-script]").forEach(element => element.hidden = false);
          let key = "name";
          let ascending = true;
          const value = row => key === "name" ? row.dataset.name.toLowerCase() : parseFloat(row.dataset[key]);
          const order = (a, b) => {
            const [x, y] = [value(a), value(b)];
            return (x < y ? -1 : x > y ? 1 : 0) * (ascending ? 1 : -1);
          };
          const sort = () => {
            for (const module of modules.sort(order)) {
              module.append(...[...module.querySelectorAll("a.file")].sort(order));
              list.append(module);
            }
            for (const button of buttons) {
              button.dataset.direction = button.dataset.sort === key ? (ascending ? "ascending" : "descending") : "";
            }
          };
          for (const button of buttons) {
            button.addEventListener("click", () => {
              ascending = button.dataset.sort === key ? !ascending : button.dataset.first === "ascending";
              key = button.dataset.sort;
              sort();
            });
          }
          filter.addEventListener("input", () => {
            const query = filter.value.trim().toLowerCase();
            for (const module of modules) {
              let hasMatch = false;
              for (const file of module.querySelectorAll("a.file")) {
                const path = (module.dataset.name + "/" + file.dataset.name).toLowerCase();
                file.hidden = query !== "" && !path.includes(query);
                hasMatch = hasMatch || !file.hidden;
              }
              module.hidden = !hasMatch;
              module.open = query !== "" && hasMatch;
            }
          });
          sort();
        })();
        """

    /// A `<details>` per module, so its files fold out without any script.
    private func moduleMarkup(_ module: ModuleTotals) -> String {
        let files = module.files.map { file in
            let name = String(file.relativePath.dropFirst(module.name.count + 1))
            let fileChange = comparison?.change(ofFile: file.relativePath, now: file.lines)
            return
                #"<a class="row file" href="\#(escapingHTML(SourcePage.sitePath(for: file.relativePath)))""#
                + "\(Self.sortKeys(name: name, lines: file.lines))>"
                + "\(Self.cells(name: name, lines: file.lines, change: fileChange))</a>"
        }
        let moduleChange = comparison?.change(ofModule: module.name, now: module.lines)
        return """
            <details class="module"\(Self.sortKeys(name: module.name, lines: module.lines))>
            <summary class="row">\(Self.cells(name: module.name, lines: module.lines, change: moduleChange))</summary>
            \(files.joined(separator: "\n"))
            </details>
            """
    }

    /// The values the index's sort script orders rows by, unformatted, so it compares
    /// numbers rather than the text shown.
    private static func sortKeys(name: String, lines: LineSummary) -> String {
        #" data-name="\#(escapingHTML(name))""#
            + #" data-percent="\#(String(format: "%.2f", lines.percent))""#
            + #" data-missed="\#(lines.count - lines.covered)" data-lines="\#(lines.count)""#
    }

    private static func changeSpan(_ change: LineChange) -> String {
        #"<span class="change \#(change.styleName)">\#(change.text)</span>"#
    }

    private static func cells(name: String, lines: LineSummary, change: LineChange?) -> String {
        let tier = lines.tier.rawValue
        let changeCell = change.map(changeSpan) ?? ""
        return #"<span class="name">\#(escapingHTML(name))</span>"#
            + #"<span class="bar"><span class="fill \#(tier)" style="width: \#(lines.percentText)"></span></span>"#
            + #"<span class="percent \#(tier)">\#(lines.percentText)</span>"# + changeCell
            + #"<span class="missed">\#(groupingDigits(lines.count - lines.covered))</span>"#
            + #"<span class="lines">\#(groupingDigits(lines.count))</span>"#
    }
}
