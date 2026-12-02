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
        <input id="filter" type="search" placeholder="Filter files" aria-label="Filter files">\(compactToggle)
        </div>
        \(groupHeadings)<div class="row columns" data-needs-script hidden>\
        <button type="button" data-sort="name" data-first="ascending">File</button>\(barHeading)\
        <button type="button" data-sort="percent" data-first="ascending">\(lineShareTitle)</button>\
        <button type="button" data-sort="missed" data-first="descending">Missed</button>\
        \(comparison == nil ? "" : Self.sortButton("change", title: "Change", cell: "change"))\
        \(regionHeadings)\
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

    /// Whether rows have more to sum up than their lines.
    private var hasOtherMetrics: Bool { hasRegions || hasBranches || hasConditions }

    private var barHeading: String {
        hasOtherMetrics
            ? Self.sortButton("overall", title: "Overall", cell: "bar")
            : #"<span class="bar"></span>"#
    }

    /// The row over the column headings that says which columns are lines' and which
    /// regions'. Lines alone need none.
    private var groupHeadings: String {
        guard hasRegions else { return "" }
        return #"<div class="row groups" data-needs-script hidden><span class="name"></span>"#
            + #"<span class="bar"></span><span class="group">Lines</span>"#
            + #"<span class="group regions">Regions</span>"#
            + (hasBranches ? #"<span class="branches"></span>"# : "")
            + (hasConditions ? #"<span class="conditions"></span>"# : "")
            + "</div>\n"
    }

    /// Switches the table to one column per metric. Lines alone already have just one.
    private var compactToggle: String {
        guard hasRegions else { return "" }
        return "\n"
            + #"<label class="compact-toggle"><input id="compact" type="checkbox"> Compact</label>"#
    }

    private var lineShareTitle: String { hasRegions ? Self.shareTitle("Lines") : "Lines" }

    /// "Cover" under the metric's group heading, and the metric itself in the compact
    /// view, which has no group headings. The stylesheet shows one of the two.
    private static func shareTitle(_ metric: String) -> String {
        #"<span class="normal-only">Cover</span><span class="compact-only">\#(metric)</span>"#
    }

    private var regionHeadings: String {
        guard hasRegions else { return "" }
        let change =
            comparison == nil
            ? "" : Self.sortButton("regionChange", title: "Change", cell: "regions-change")
        return Self.sortButton("regionPercent", title: Self.shareTitle("Regions"), cell: "regions")
            + #"<button type="button" class="regions-missed" data-sort="regionMissed" data-first="descending">Missed</button>"#
            + change
    }

    /// A heading that sorts by a share or change, the worst rows first.
    private static func sortButton(_ key: String, title: String, cell: String) -> String {
        #"<button type="button" class="\#(cell)" data-sort="\#(key)" data-first="ascending">\#(title)</button>"#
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

    /// Lines alone fill one row of cards. With regions, the two coverage cards share
    /// the first row and their missed counts the second, so neither metric leads.
    private var cardsMarkup: String {
        let total = LineSummary(adding: modules.map(\.lines))
        let files = modules.flatMap(\.files)
        let lineCard = lineCard(total)
        let missedLines = Self.card(
            title: "Missed lines", value: groupingDigits(total.count - total.covered),
            detail: comparison.map { Self.missedChangeSpan($0.missedLineChange(now: total)) } ?? "")
        let newFiles = comparison.map { "\($0.newFileCount(in: files)) new since baseline" } ?? ""
        let fileCard = Self.card(
            title: "Files", value: groupingDigits(files.count), detail: newFiles)
        let rows =
            if let regions = CoverageCount(addingPresent: files.map(\.regions)) {
                Self.cardRow(
                    [lineCard, regionCard(regions)], classes: "cards pair",
                    label: "Coverage summary")
                    + Self.cardRow(
                        [missedLines, missedRegionCard(regions), fileCard], classes: "cards counts",
                        label: "Coverage counts")
            } else {
                Self.cardRow(
                    [lineCard, missedLines, fileCard], classes: "cards", label: "Coverage summary")
            }
        return rows + otherMetricCards(files)
    }

    private func lineCard(_ total: LineSummary) -> String {
        let change =
            comparison.map { Self.changeSpan($0.changeOfTotal(now: total)) + " since baseline · " }
            ?? ""
        return Self.card(
            title: "Line coverage", value: total.percentText,
            detail: change
                + "\(groupingDigits(total.covered)) of \(groupingDigits(total.count)) lines"
                + trend.sparkline)
    }

    private func regionCard(_ regions: CoverageCount) -> String {
        Self.card(
            title: "Region coverage", value: regions.percentText,
            detail: metricDetail(
                regions, noun: "regions", change: comparison?.regionChange(now: regions))
                + trend.regionSparkline)
    }

    private func missedRegionCard(_ regions: CoverageCount) -> String {
        let detail =
            comparison.map { baseline in
                baseline.missedRegionChange(now: regions).map(Self.missedChangeSpan)
                    ?? Self.changeSpan(.new) + " since baseline"
            } ?? ""
        return Self.card(
            title: "Missed regions", value: groupingDigits(regions.total - regions.covered),
            detail: detail)
    }

    /// Fewer missed is the improvement, so a fall is styled as `up`.
    private static func missedChangeSpan(_ difference: Int) -> String {
        let style = difference < 0 ? "up" : difference > 0 ? "down" : "flat"
        let sign = difference > 0 ? "+" : ""
        return
            #"<span class="change \#(style)">\#(sign)\#(groupingDigits(difference)) since baseline</span>"#
    }

    /// Branch and condition cards, for the exports that count them.
    private func otherMetricCards(_ files: [FileTotals]) -> String {
        var cards = [String]()
        if let branches = CoverageCount(addingPresent: files.map(\.branches)) {
            cards.append(
                Self.card(
                    title: "Branch coverage", value: branches.percentText,
                    detail: metricDetail(
                        branches, noun: "outcomes", change: comparison?.branchChange(now: branches))
                ))
        }
        if let conditions = CoverageCount(addingPresent: files.map(\.conditions)) {
            cards.append(
                Self.card(
                    title: "Condition coverage", value: conditions.percentText,
                    detail: metricDetail(
                        conditions, noun: "conditions",
                        change: comparison?.conditionChange(now: conditions))))
        }
        return cards.isEmpty
            ? "" : Self.cardRow(cards, classes: "cards secondary", label: "Additional coverage")
    }

    private static func cardRow(_ cards: [String], classes: String, label: String) -> String {
        #"<section class="\#(classes)" aria-label="\#(label)">"# + cards.joined() + "</section>"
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
            // Rows without the value go last, whichever way the rest are sorted.
            if (Number.isNaN(x) || Number.isNaN(y)) return Number.isNaN(x) - Number.isNaN(y);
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
          const compact = document.getElementById("compact");
          if (compact) {
            const storageKey = "covane.compact";
            // Browsers may refuse storage; the view then just starts out normal.
            try { compact.checked = localStorage.getItem(storageKey) === "true"; } catch {}
            const shareColumns = { missed: "percent", change: "percent", regionMissed: "regionPercent", regionChange: "regionPercent" };
            const apply = () => {
              document.body.classList.toggle("compact", compact.checked);
              // Never leave the rows ordered by a column the compact view hides.
              if (compact.checked && key in shareColumns) {
                key = shareColumns[key];
                ascending = true;
              }
              sort();
            };
            compact.addEventListener("change", () => {
              try { localStorage.setItem(storageKey, compact.checked); } catch {}
              apply();
            });
            apply();
          } else {
            sort();
          }
        })();
        """

    /// A `<details>` per module, so its files fold out without any script.
    private func moduleMarkup(_ module: ModuleTotals) -> String {
        let files = module.files.map { file in
            let values = RowValues(
                name: String(file.relativePath.dropFirst(module.name.count + 1)),
                lines: file.lines,
                change: comparison?.change(ofFile: file.relativePath, now: file.lines),
                regions: file.regions,
                regionChange: file.regions.flatMap { now in
                    comparison?.regionChange(ofFile: file.relativePath, now: now)
                },
                branches: file.branches, conditions: file.conditions)
            return
                #"<a class="row file" href="\#(escapingHTML(SourcePage.sitePath(for: file.relativePath)))""#
                + "\(sortKeys(values))>\(cells(values))</a>"
        }
        let values = RowValues(
            name: module.name, lines: module.lines,
            change: comparison?.change(ofModule: module.name, now: module.lines),
            regions: module.regions,
            regionChange: module.regions.flatMap { now in
                comparison?.regionChange(ofModule: module.name, now: now)
            },
            branches: module.branches, conditions: module.conditions)
        return """
            <details class="module"\(sortKeys(values))>
            <summary class="row">\(cells(values))</summary>
            \(files.joined(separator: "\n"))
            </details>
            """
    }

    /// The values the index's sort script orders rows by, unformatted, so it compares
    /// numbers rather than the text shown. A value a row lacks, or a change from
    /// nothing, has no key.
    private func sortKeys(_ row: RowValues) -> String {
        var keys =
            #" data-name="\#(escapingHTML(row.name))""#
            + #" data-percent="\#(Self.sortNumber(row.lines.percent))""#
            + #" data-missed="\#(row.lines.count - row.lines.covered)" data-lines="\#(row.lines.count)""#
        if case .points(let points) = row.change {
            keys += #" data-change="\#(Self.sortNumber(points))""#
        }
        if let regions = row.regions {
            let share = LineSummary(count: regions.total, covered: regions.covered)
            keys +=
                #" data-region-percent="\#(Self.sortNumber(share.percent))""#
                + #" data-region-missed="\#(regions.total - regions.covered)""#
        }
        if case .points(let points) = row.regionChange {
            keys += #" data-region-change="\#(Self.sortNumber(points))""#
        }
        if let overall = overall(of: row) {
            keys += #" data-overall="\#(Self.sortNumber(overall.percent))""#
        }
        return keys
    }

    private static func sortNumber(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    private static func changeSpan(_ change: CoverageChange) -> String {
        #"<span class="change \#(change.styleName)">\#(change.text)</span>"#
    }

    /// What one module's or file's row shows. The changes are nil without a baseline.
    private struct RowValues {
        let name: String
        let lines: LineSummary
        let change: CoverageChange?
        let regions: CoverageCount?
        let regionChange: CoverageChange?
        let branches: CoverageCount?
        let conditions: CoverageCount?
    }

    private func cells(_ row: RowValues) -> String {
        let tier = row.lines.tier.rawValue
        let changeCell = row.change.map(Self.changeSpan) ?? ""
        let branchCell = hasBranches ? Self.countCell(row.branches, className: "branches") : ""
        let conditionCell =
            hasConditions ? Self.countCell(row.conditions, className: "conditions") : ""
        return #"<span class="name">\#(escapingHTML(row.name))</span>"#
            + barMarkup(row)
            + #"<span class="percent \#(tier)">\#(row.lines.percentText)</span>"#
            + #"<span class="missed">\#(groupingDigits(row.lines.count - row.lines.covered))</span>"#
            + changeCell
            + (hasRegions ? regionCells(row) : "")
            + branchCell + conditionCell
    }

    /// The row summed up across its metrics; nil on a page of lines alone, whose bar
    /// needs no summing up.
    private func overall(of row: RowValues) -> OverallCoverage? {
        guard hasOtherMetrics else { return nil }
        return OverallCoverage(
            lines: row.lines, regions: row.regions, branches: row.branches,
            conditions: row.conditions)
    }

    private func barMarkup(_ row: RowValues) -> String {
        let overall = overall(of: row)
        let tier = overall?.tier ?? row.lines.tier
        let width = overall?.percentText ?? row.lines.percentText
        let tooltip = overall.map { #" title="\#($0.breakdown)""# } ?? ""
        return
            #"<span class="bar"\#(tooltip)><span class="fill \#(tier.rawValue)" style="width: \#(width)"></span></span>"#
    }

    /// Share, missed and, with a baseline, change, as for lines; dashes where this row
    /// has no region data while others do.
    private func regionCells(_ row: RowValues) -> String {
        let share =
            row.regions.map { regions in
                #"<span class="percent \#(regions.tier.rawValue)">\#(regions.percentText)</span>"#
            } ?? "–"
        let missed = row.regions.map { groupingDigits($0.total - $0.covered) } ?? "–"
        let change =
            comparison == nil
            ? ""
            : #"<span class="regions-change">\#(row.regionChange.map(Self.changeSpan) ?? "–")</span>"#
        return #"<span class="regions">\#(share)</span>"#
            + #"<span class="regions-missed">\#(missed)</span>"# + change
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
