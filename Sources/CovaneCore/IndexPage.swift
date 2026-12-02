import Foundation

/// Coverage cards and every module, each folding out its files.
public struct IndexPage: Sendable {
    public static let sitePath = "index.html"
    private let title: String
    private let modules: [ModuleTotals]
    private let tests: TestRun?
    private let run: ReportHeader
    private let comparison: BaselineComparison?
    private let hasRegions: Bool
    private let hasBranches: Bool
    private let trend: CoverageTrend
    private let hasConditions: Bool

    /// - Parameters:
    ///   - title: the site's name, shown as given in the page's title and heading.
    ///   - tests: results add the Tests tab; counts alone do not create a page.
    ///   - commit: the commit the report was built from, shortened in the header.
    ///   - subject: the commit's first message line.
    ///   - historyPath: the History destination relative to the report root, if available.
    ///   - trend: the line series shown in the coverage card.
    ///   - baseline: an earlier run to compare with; with it, the table gets a change
    ///     column.
    public init(
        title: String, files: [FileTotals], tests: TestRun?, commit: String?,
        baseline: RunTotals? = nil, subject: String? = nil, historyPath: String? = nil,
        trend: CoverageTrend = CoverageTrend(runs: [])
    ) {
        self.trend = trend
        self.comparison = baseline.map(BaselineComparison.init)
        self.title = title
        self.modules = ModuleTotals.grouping(files)
        self.hasRegions = files.contains { $0.regions != nil }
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
        </header>
        <main>
        \(cardsMarkup)
        <p class="legend"><span class="key high"></span>90% and up \
        <span class="key medium"></span>75% and up <span class="key low"></span>below 75%</p>
        <div class="toolbar" data-needs-script hidden>
        <input id="filter" type="search" placeholder="Filter files" aria-label="Filter files">
        </div>
        <div class="row columns" data-needs-script hidden>\
        <button type="button" data-sort="name" data-first="ascending">File</button><span class="bar"></span>\
        <button type="button" data-sort="percent" data-first="ascending">Lines</button>\
        <button type="button" data-sort="missed" data-first="descending">Missed</button>\
        \(comparison == nil ? "" : #"<span class="change">Change</span>"#)\
        \(hasRegions ? #"<span class="regions">Regions</span>"# : "")\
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
        if hasRegions { classes.append("has-regions") }
        if hasBranches { classes.append("has-branches") }
        if hasConditions { classes.append("has-conditions") }
        return classes.joined(separator: " ")
    }

    private var hasTestsPage: Bool {
        if case .results = tests { true } else { false }
    }

    private var cardsMarkup: String {
        let total = LineSummary(adding: modules.map(\.lines))
        let files = modules.flatMap(\.files)
        let coverageChange =
            comparison.map { Self.changeSpan($0.changeOfTotal(now: total)) + " since baseline · " }
            ?? ""
        let missedChange =
            comparison.map { baseline in
                let difference = baseline.missedLineChange(now: total)
                let style = difference < 0 ? "up" : difference > 0 ? "down" : "flat"
                let sign = difference > 0 ? "+" : ""
                return
                    #"<span class="change \#(style)">\#(sign)\#(groupingDigits(difference)) since baseline</span>"#
            } ?? ""
        let newFiles = comparison.map { "\($0.newFileCount(in: files)) new since baseline" } ?? ""
        let cards = [
            Self.card(
                title: "Line coverage", value: total.percentText,
                detail: coverageChange
                    + "\(groupingDigits(total.covered)) of \(groupingDigits(total.count)) lines"
                    + trend.sparkline),
            Self.card(
                title: "Missed lines", value: groupingDigits(total.count - total.covered),
                detail: missedChange),
            Self.card(title: "Files", value: groupingDigits(files.count), detail: newFiles),
        ]
        var additional = [String]()
        if let regions = CoverageCount(addingPresent: files.map(\.regions)) {
            additional.append(
                Self.card(
                    title: "Region coverage", value: regions.percentText,
                    detail: metricDetail(
                        regions, noun: "regions", change: comparison?.regionChange(now: regions))))
        }
        if let branches = CoverageCount(addingPresent: files.map(\.branches)) {
            additional.append(
                Self.card(
                    title: "Branch coverage", value: branches.percentText,
                    detail: metricDetail(
                        branches, noun: "outcomes", change: comparison?.branchChange(now: branches))
                ))
        }
        if let conditions = CoverageCount(addingPresent: files.map(\.conditions)) {
            additional.append(
                Self.card(
                    title: "Condition coverage", value: conditions.percentText,
                    detail: metricDetail(
                        conditions, noun: "conditions",
                        change: comparison?.conditionChange(now: conditions))))
        }
        let secondary =
            additional.isEmpty
            ? ""
            : #"<section class="cards secondary" aria-label="Additional coverage">"#
                + additional.joined() + "</section>"
        return #"<section class="cards" aria-label="Coverage summary">"# + cards.joined()
            + "</section>" + secondary
    }

    private static func card(title: String, value: String, detail: String) -> String {
        #"<article class="card"><h2>\#(title)</h2><p class="value">\#(value)</p><p class="detail">\#(detail)</p></article>"#
    }

    private func metricDetail(
        _ count: CoverageCount, noun: String, change: CoverageChange?
    ) -> String {
        let delta = change.map { Self.changeSpan($0) + " since baseline · " } ?? ""
        return delta + "\(groupingDigits(count.covered)) of \(groupingDigits(count.total)) \(noun)"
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
                + "\(cells(name: name, lines: file.lines, change: fileChange, counts: RowCounts(file)))</a>"
        }
        let moduleChange = comparison?.change(ofModule: module.name, now: module.lines)
        return """
            <details class="module"\(Self.sortKeys(name: module.name, lines: module.lines))>
            <summary class="row">\(cells(name: module.name, lines: module.lines, change: moduleChange, counts: RowCounts(module)))</summary>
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

    private static func changeSpan(_ change: CoverageChange) -> String {
        #"<span class="change \#(change.styleName)">\#(change.text)</span>"#
    }

    /// The metrics a row may show beyond its lines.
    private struct RowCounts {
        let regions: CoverageCount?
        let branches: CoverageCount?
        let conditions: CoverageCount?

        init(_ file: FileTotals) {
            (regions, branches, conditions) = (file.regions, file.branches, file.conditions)
        }

        init(_ module: ModuleTotals) {
            (regions, branches, conditions) = (module.regions, module.branches, module.conditions)
        }
    }

    private func cells(
        name: String, lines: LineSummary, change: CoverageChange?, counts: RowCounts
    ) -> String {
        let tier = lines.tier.rawValue
        let changeCell = change.map(Self.changeSpan) ?? ""
        let regionCell = hasRegions ? Self.countCell(counts.regions, className: "regions") : ""
        let branchCell = hasBranches ? Self.countCell(counts.branches, className: "branches") : ""
        let conditionCell =
            hasConditions ? Self.countCell(counts.conditions, className: "conditions") : ""
        return #"<span class="name">\#(escapingHTML(name))</span>"#
            + #"<span class="bar"><span class="fill \#(tier)" style="width: \#(lines.percentText)"></span></span>"#
            + #"<span class="percent \#(tier)">\#(lines.percentText)</span>"#
            + #"<span class="missed">\#(groupingDigits(lines.count - lines.covered))</span>"#
            + changeCell
            + regionCell + branchCell + conditionCell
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
