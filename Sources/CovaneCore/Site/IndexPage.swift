import Foundation

/// Coverage cards and every module, each folding out its files.
public struct IndexPage: Sendable {
    public static let sitePath = "index.html"
    private let title: String
    private let files: [FileTotals]
    private let nodes: [TreeNode]
    private let tests: TestRun?
    private let run: ReportHeader
    private let comparison: BaselineComparison?
    private let baselineNotice: String?
    private let hasRegions: Bool
    private let hasBranches: Bool
    private let trend: CoverageTrend
    private let hasConditions: Bool

    /// - Parameters:
    ///   - title: the site's name, shown as given in the page's title and heading.
    ///   - tests: results add the Tests tab; counts alone do not create a page.
    ///   - commit: the commit the report was built from, shortened in the header.
    ///   - subject: the commit's first message line.
    ///   - date: when the report was built, shown in UTC below the heading.
    ///   - historyPath: the History destination relative to the report root, if available.
    ///   - trend: the line series shown in the coverage card.
    ///   - baseline: an earlier run to compare with; with it, the table gets a change
    ///     column.
    ///   - baselineNotice: an optional warning shown above the cards when baseline loading failed.
    public init(
        title: String, files: [FileTotals], tests: TestRun?, commit: String?,
        baseline: RunTotals? = nil, baselineNotice: String? = nil, subject: String? = nil,
        date: Date? = nil, historyPath: String? = nil,
        trend: CoverageTrend = CoverageTrend(runs: [])
    ) {
        self.trend = trend
        self.comparison = baseline.map(BaselineComparison.init)
        self.baselineNotice = baselineNotice
        self.title = title
        self.files = files
        self.nodes = Self.buildTree(files)
        self.hasRegions = files.contains { $0.regions != nil }
        self.hasBranches = files.contains { $0.branches != nil }
        self.hasConditions = files.contains { $0.conditions != nil }
        self.tests = tests
        self.run = ReportHeader(
            commit: commit, subject: subject, date: date, historyPath: historyPath)
    }

    public var html: String {
        let header = SiteHeader(
            title: title, currentTab: .coverage, hasTestsPage: hasTestsPage, rootPath: "", run: run)
        return TemplateRenderer.embedded.renderEmbedded(
            "index",
            with: [
                "pageTitle": .string(header.pageTitle),
                "stylesheetHref": .string(SiteStylesheet.fileName),
                "bodyClass": .string(bodyClasses),
                "header": header.templateValue,
                "scripts": .array([.string(EmbeddedWebAssets.Scripts.indexSortFilter)]),
                "cardRows": .array(cardRowValues),
                "hasRegions": .bool(hasRegions),
                "hasBranches": .bool(hasBranches),
                "hasConditions": .bool(hasConditions),
                "hasOtherMetrics": .bool(hasOtherMetrics),
                "hasBaseline": .bool(comparison != nil),
                "baselineNotice": baselineNotice.map(TemplateValue.string) ?? .bool(false),
                "nodesHtml": .string(renderNodes(nodes, depth: 0)),
            ]
        )
    }

    /// Whether rows have more to sum up than their lines.
    private var hasOtherMetrics: Bool { hasRegions || hasBranches || hasConditions }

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
    private var cardRowValues: [TemplateValue] {
        let total = LineSummary(adding: files.map(\.lines))
        let lineCard = lineCardValue(total)
        let missedLines = Self.cardValue(
            title: "Missed lines",
            value: groupingDigits(total.count - total.covered),
            change: comparison.map { Self.missedChangeValue($0.missedLineChange(now: total)) })
        let newFiles = comparison.map { "\($0.newFileCount(in: files)) new since baseline" }
        let fileCard = Self.cardValue(
            title: "Files", value: groupingDigits(files.count), detailText: newFiles)
        var rows: [TemplateValue] =
            if let regions = CoverageCount(addingPresent: files.map(\.regions)) {
                [
                    Self.cardRowValue(
                        [lineCard, regionCardValue(regions)],
                        classes: "cards pair", label: "Coverage summary"),
                    Self.cardRowValue(
                        [missedLines, missedRegionCardValue(regions), fileCard],
                        classes: "cards counts", label: "Coverage counts"),
                ]
            } else {
                [
                    Self.cardRowValue(
                        [lineCard, missedLines, fileCard],
                        classes: "cards", label: "Coverage summary")
                ]
            }
        if let secondary = otherMetricCardRowValue(files) {
            rows.append(secondary)
        }
        return rows
    }

    private func lineCardValue(_ total: LineSummary) -> TemplateValue {
        let change = comparison.map { Self.changeValue($0.changeOfTotal(now: total)) }
        return Self.cardValue(
            title: "Line coverage",
            value: total.percentText,
            change: change,
            changeSuffix: change == nil ? nil : " since baseline · ",
            detailText: "\(groupingDigits(total.covered)) of \(groupingDigits(total.count)) lines",
            sparkline: trend.sparkline)
    }

    private func regionCardValue(_ regions: CoverageCount) -> TemplateValue {
        metricCardValue(
            title: "Region coverage", count: regions, noun: "regions",
            change: comparison?.regionChange(now: regions),
            sparkline: trend.regionSparkline)
    }

    private func missedRegionCardValue(_ regions: CoverageCount) -> TemplateValue {
        var change: TemplateValue?
        var changeSuffix: String?
        if let comparison {
            if let difference = comparison.missedRegionChange(now: regions) {
                change = Self.missedChangeValue(difference)
            } else {
                change = Self.changeValue(.new)
                changeSuffix = " since baseline"
            }
        }
        return Self.cardValue(
            title: "Missed regions",
            value: groupingDigits(regions.total - regions.covered),
            change: change,
            changeSuffix: changeSuffix)
    }

    /// Branch and condition cards, for the exports that count them.
    private func otherMetricCardRowValue(_ files: [FileTotals]) -> TemplateValue? {
        var cards = [TemplateValue]()
        if let branches = CoverageCount(addingPresent: files.map(\.branches)) {
            cards.append(
                metricCardValue(
                    title: "Branch coverage", count: branches, noun: "outcomes",
                    change: comparison?.branchChange(now: branches)))
        }
        if let conditions = CoverageCount(addingPresent: files.map(\.conditions)) {
            cards.append(
                metricCardValue(
                    title: "Condition coverage", count: conditions, noun: "conditions",
                    change: comparison?.conditionChange(now: conditions)))
        }
        return cards.isEmpty
            ? nil
            : Self.cardRowValue(cards, classes: "cards secondary", label: "Additional coverage")
    }

    private func metricCardValue(
        title: String, count: CoverageCount, noun: String,
        change: CoverageChange?, sparkline: String = ""
    ) -> TemplateValue {
        let changeValue = change.map(Self.changeValue)
        let detail = "\(groupingDigits(count.covered)) of \(groupingDigits(count.total)) \(noun)"
        return Self.cardValue(
            title: title,
            value: count.percentText,
            change: changeValue,
            changeSuffix: changeValue == nil ? nil : " since baseline · ",
            detailText: detail,
            sparkline: sparkline)
    }

    private static func cardRowValue(
        _ cards: [TemplateValue], classes: String, label: String
    ) -> TemplateValue {
        .object([
            "classes": .string(classes),
            "label": .string(label),
            "cards": .array(cards),
        ])
    }

    private static func cardValue(
        title: String, value: String, change: TemplateValue? = nil,
        changeSuffix: String? = nil, detailText: String? = nil, sparkline: String = ""
    ) -> TemplateValue {
        var fields: [String: TemplateValue] = [
            "title": .string(title),
            "value": .string(value),
        ]
        if let change { fields["change"] = change }
        if let changeSuffix { fields["changeSuffix"] = .string(changeSuffix) }
        if let detailText { fields["detailText"] = .string(detailText) }
        if !sparkline.isEmpty { fields["sparkline"] = .string(sparkline) }
        return .object(fields)
    }

    /// Fewer missed is the improvement, so a fall is styled as `up`.
    private static func missedChangeValue(_ difference: Int) -> TemplateValue {
        let style = difference < 0 ? "up" : difference > 0 ? "down" : "flat"
        let sign = difference > 0 ? "+" : ""
        return .object([
            "style": .string(style),
            "text": .string("\(sign)\(groupingDigits(difference)) since baseline"),
        ])
    }

    private enum TreeNode {
        case folder(FolderNode)
        case file(name: String, file: FileTotals)

        var name: String {
            switch self {
            case .folder(let folder): folder.name
            case .file(let name, _): name
            }
        }
    }

    private struct FolderNode {
        let name: String
        let path: String
        let children: [TreeNode]
        let lines: LineSummary
        let regions: CoverageCount?
        let branches: CoverageCount?
        let conditions: CoverageCount?
    }

    private static func buildTree(_ files: [FileTotals]) -> [TreeNode] {
        let entries = files.map { file in
            (parts: file.relativePath.split(separator: "/").map(String.init), file: file)
        }
        return buildNodes(entries, prefix: "")
    }

    private static func buildNodes(
        _ entries: [(parts: [String], file: FileTotals)], prefix: String
    ) -> [TreeNode] {
        var directFiles: [TreeNode] = []
        var groupedFolders: [String: [(parts: [String], file: FileTotals)]] = [:]

        for entry in entries {
            guard let head = entry.parts.first else { continue }
            if entry.parts.count == 1 {
                directFiles.append(.file(name: head, file: entry.file))
            } else {
                groupedFolders[head, default: []].append(
                    (parts: Array(entry.parts.dropFirst()), file: entry.file))
            }
        }

        let folderNodes: [TreeNode] = groupedFolders.map { name, subEntries in
            let path = prefix.isEmpty ? name : "\(prefix)/\(name)"
            let children = buildNodes(subEntries, prefix: path)
            let subFiles = subEntries.map(\.file)
            return .folder(
                FolderNode(
                    name: name, path: path, children: children,
                    lines: LineSummary(adding: subFiles.map(\.lines)),
                    regions: CoverageCount(addingPresent: subFiles.map(\.regions)),
                    branches: CoverageCount(addingPresent: subFiles.map(\.branches)),
                    conditions: CoverageCount(addingPresent: subFiles.map(\.conditions))))
        }

        return folderNodes.sorted { $0.name < $1.name } + directFiles.sorted { $0.name < $1.name }
    }

    private func renderNodes(_ nodes: [TreeNode], depth: Int) -> String {
        let nodeValues = nodes.map { nodeValue($0, depth: depth) }
        return TemplateRenderer.embedded.renderEmbedded(
            "partials/index-node",
            with: .object([
                "nodes": .array(nodeValues),
                "hasRegions": .bool(hasRegions),
                "hasBranches": .bool(hasBranches),
                "hasConditions": .bool(hasConditions),
                "hasBaseline": .bool(comparison != nil),
                "hasOtherMetrics": .bool(hasOtherMetrics),
            ]))
    }

    private func nodeValue(_ node: TreeNode, depth: Int) -> TemplateValue {
        var fields: [String: TemplateValue]
        switch node {
        case .file(let name, let file):
            fields = fileRowFields(file, displayName: name)
            fields["isFolder"] = .bool(false)
        case .folder(let folder):
            let values = RowValues(
                name: folder.name, lines: folder.lines,
                change: comparison?.change(ofFolder: folder.path, now: folder.lines),
                regions: folder.regions,
                regionChange: folder.regions.flatMap { now in
                    comparison?.regionChange(ofFolder: folder.path, now: now)
                },
                branches: folder.branches, conditions: folder.conditions)
            fields = rowFields(values)
            fields["isFolder"] = .bool(true)
            fields["childrenHtml"] = .string(renderNodes(folder.children, depth: depth + 1))
        }
        if depth > 0 {
            fields["depth"] = .string("\(depth)")
        }
        return .object(fields)
    }

    private func fileRowFields(_ file: FileTotals, displayName: String) -> [String: TemplateValue] {
        let values = RowValues(
            name: displayName,
            lines: file.lines,
            change: comparison?.change(ofFile: file.relativePath, now: file.lines),
            regions: file.regions,
            regionChange: file.regions.flatMap { now in
                comparison?.regionChange(ofFile: file.relativePath, now: now)
            },
            branches: file.branches, conditions: file.conditions)
        var fields = rowFields(values)
        fields["href"] = .string(SourcePage.sitePath(for: file.relativePath))
        return fields
    }

    private static func sortNumber(_ value: Double) -> String {
        String(format: "%.2f", value)
    }

    private static func changeValue(_ change: CoverageChange) -> TemplateValue {
        .object([
            "style": .string(change.styleName),
            "text": .string(change.text),
        ])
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

    private func rowFields(_ row: RowValues) -> [String: TemplateValue] {
        let overall = overall(of: row)
        var fields: [String: TemplateValue] = [
            "name": .string(row.name),
            "percentSort": .string(Self.sortNumber(row.lines.percent)),
            "missedSort": .string("\(row.lines.count - row.lines.covered)"),
            "linesSort": .string("\(row.lines.count)"),
            "barTier": .string((overall?.tier ?? row.lines.tier).rawValue),
            "barWidth": .string(overall?.percentText ?? row.lines.percentText),
            "lineTier": .string(row.lines.tier.rawValue),
            "linePercentText": .string(row.lines.percentText),
            "missedLinesText": .string(groupingDigits(row.lines.count - row.lines.covered)),
            // Shadow parent module fields on the Mustache scope stack when a file lacks them.
            "changeSort": .bool(false),
            "regionPercentSort": .bool(false),
            "regionPercent": .bool(false),
            "regionChangeSort": .bool(false),
            "overallSort": .bool(false),
            "overallBreakdown": .bool(false),
            "change": .bool(false),
            "regionChange": .bool(false),
            "branches": .bool(false),
            "conditions": .bool(false),
        ]
        if case .points(let points) = row.change {
            fields["changeSort"] = .string(Self.sortNumber(points))
        }
        if let regions = row.regions {
            let share = LineSummary(count: regions.total, covered: regions.covered)
            fields["regionPercentSort"] = .string(Self.sortNumber(share.percent))
            fields["regionMissedSort"] = .string("\(regions.total - regions.covered)")
            fields["regionPercent"] = .object([
                "tier": .string(regions.tier.rawValue),
                "text": .string(regions.percentText),
            ])
            fields["regionMissedText"] = .string(groupingDigits(regions.total - regions.covered))
        } else {
            fields["regionMissedText"] = .string("–")
        }
        if case .points(let points) = row.regionChange {
            fields["regionChangeSort"] = .string(Self.sortNumber(points))
        }
        if let overall {
            fields["overallSort"] = .string(Self.sortNumber(overall.percent))
            fields["overallBreakdown"] = .string(overall.breakdown)
        }
        if let change = row.change {
            fields["change"] = Self.changeValue(change)
        }
        if let regionChange = row.regionChange {
            fields["regionChange"] = Self.changeValue(regionChange)
        }
        if let branches = row.branches {
            fields["branches"] = Self.countValue(branches)
        }
        if let conditions = row.conditions {
            fields["conditions"] = Self.countValue(conditions)
        }
        return fields
    }

    /// The row summed up across its metrics; nil on a page of lines alone, whose bar
    /// needs no summing up.
    private func overall(of row: RowValues) -> OverallCoverage? {
        guard hasOtherMetrics else { return nil }
        return OverallCoverage(
            lines: row.lines, regions: row.regions, branches: row.branches,
            conditions: row.conditions)
    }

    private static func countValue(_ count: CoverageCount) -> TemplateValue {
        .object([
            "tier": .string(count.tier.rawValue),
            "percentText": .string(count.percentText),
            "counts": .string("\(groupingDigits(count.covered))/\(groupingDigits(count.total))"),
        ])
    }
}
