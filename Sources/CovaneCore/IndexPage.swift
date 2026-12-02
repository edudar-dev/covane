import Foundation

/// The site's front page: the run's headline and every module, each folding out its files.
public struct IndexPage: Sendable {
    public static let sitePath = "index.html"
    private let title: String
    private let modules: [ModuleTotals]
    private let tests: TestRun?
    private let run: ReportHeader
    private let comparison: BaselineComparison?
    private let hasBranches: Bool
    private let hasConditions: Bool

    /// - Parameters:
    ///   - title: the site's name, shown as given in the page's title and heading.
    ///   - tests: the run's tests; nil leaves them out of the headline. With results, the
    ///     headline links the test results page beside this one.
    ///   - commit: the commit the report was built from, shortened in the header.
    ///   - subject: the commit's first message line.
    ///   - historyPath: the History destination relative to the report root, if available.
    ///   - baseline: an earlier run to compare with; with it, the table gets a change
    ///     column.
    public init(
        title: String, files: [FileTotals], tests: TestRun?, commit: String?,
        baseline: RunTotals? = nil, subject: String? = nil, historyPath: String? = nil
    ) {
        self.comparison = baseline.map(BaselineComparison.init)
        self.title = title
        self.modules = ModuleTotals.grouping(files)
        self.hasBranches = files.contains { $0.branches != nil }
        self.hasConditions = files.contains { $0.conditions != nil }
        self.tests = tests
        self.run = ReportHeader(commit: commit, subject: subject, historyPath: historyPath)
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
        <body class="\(bodyClasses)">
        <header class="page-header">
        \(SiteHeader(title: title, currentTab: .coverage, hasTestsPage: hasTestsPage, rootPath: "", run: run).html)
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
        <button type="button" data-sort="lines" data-first="descending">Total</button>\
        \(hasBranches ? #"<span class="branches">Branches</span>"# : "")\
        \(hasConditions ? #"<span class="conditions">Conditions</span>"# : "")</div>
        <div class="modules">
        \(modules.map(moduleMarkup).joined(separator: "\n"))
        </div>
        </main>
        <script>\(Self.sortAndFilterScript)</script>
        </body>
        </html>

        """
    }

    /// The classes the stylesheet keys its extra columns on.
    private var bodyClasses: String {
        var classes = ["index-page"]
        if comparison != nil { classes.append("has-baseline") }
        if hasBranches { classes.append("has-branches") }
        if hasConditions { classes.append("has-conditions") }
        return classes.joined(separator: " ")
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
                + "\(cells(name: name, lines: file.lines, change: fileChange, branches: file.branches, conditions: file.conditions))</a>"
        }
        let moduleChange = comparison?.change(ofModule: module.name, now: module.lines)
        return """
            <details class="module"\(Self.sortKeys(name: module.name, lines: module.lines))>
            <summary class="row">\(cells(name: module.name, lines: module.lines, change: moduleChange, branches: module.branches, conditions: module.conditions))</summary>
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

    private func cells(
        name: String, lines: LineSummary, change: LineChange?, branches: CoverageCount?,
        conditions: CoverageCount?
    ) -> String {
        let tier = lines.tier.rawValue
        let changeCell = change.map(Self.changeSpan) ?? ""
        let branchCell = hasBranches ? Self.countCell(branches, className: "branches") : ""
        let conditionCell = hasConditions ? Self.countCell(conditions, className: "conditions") : ""
        return #"<span class="name">\#(escapingHTML(name))</span>"#
            + #"<span class="bar"><span class="fill \#(tier)" style="width: \#(lines.percentText)"></span></span>"#
            + #"<span class="percent \#(tier)">\#(lines.percentText)</span>"# + changeCell
            + #"<span class="missed">\#(groupingDigits(lines.count - lines.covered))</span>"#
            + #"<span class="lines">\#(groupingDigits(lines.count))</span>"#
            + branchCell + conditionCell
    }

    /// The share in its tier colour and the counts it comes from; a dash where this
    /// file or module has no data while others do.
    private static func countCell(_ count: CoverageCount?, className: String) -> String {
        guard let count else { return #"<span class="\#(className)">–</span>"# }
        return #"<span class="\#(className)"><span class="percent \#(count.tier.rawValue)">"#
            + "\(count.percentText)</span> \(groupingDigits(count.covered))/"
            + "\(groupingDigits(count.total))</span>"
    }
}
