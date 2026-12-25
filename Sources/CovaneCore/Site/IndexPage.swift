import Foundation

/// Coverage metrics and every module, each folding out its files.
public struct IndexPage: Sendable {
    public static let sitePath = "index.html"
    private let thresholds: CoverageThresholds
    private let title: String
    private let files: [FileTotals]
    private let nodes: [TreeNode]
    private let tests: TestRun?
    private let run: ReportHeader
    private let comparison: BaselineComparison?
    private let baselineNotice: String?
    private let incompleteCoverage: Bool
    private let hasRegions: Bool
    private let hasBranches: Bool
    private let trend: CoverageTrend
    private let hasConditions: Bool

    /// - Parameters:
    ///   - title: the site's name, shown as given in the page's title and heading.
    ///   - tests: results add the Tests tab; counts alone do not create a page.
    ///   - commit: the commit the report was built from, shortened in the header.
    ///   - subject: the commit's first message line.
    ///   - date: when the report was built, shown in the viewer's time zone below the heading.
    ///   - historyPath: the History destination relative to the report root, if available.
    ///   - trend: the series drawn as sparklines beside the line and region metrics.
    ///   - baseline: an earlier run to compare with; with it, the table gets a change
    ///     column.
    ///   - baselineNotice: an optional warning shown above the metrics when baseline loading failed.
    public init(
        title: String, files: [FileTotals], tests: TestRun?, commit: String?,
        baseline: RunTotals? = nil, baselineNotice: String? = nil, subject: String? = nil,
        date: Date? = nil, historyPath: String? = nil,
        trend: CoverageTrend = CoverageTrend(runs: []), icon: ReportIcon? = nil,
        thresholds: CoverageThresholds = .defaults, incompleteCoverage: Bool = false
    ) {
        self.thresholds = thresholds
        self.trend = trend
        self.incompleteCoverage = incompleteCoverage
        self.comparison = incompleteCoverage ? nil : baseline.map(BaselineComparison.init)
        self.baselineNotice = incompleteCoverage ? nil : baselineNotice
        self.title = title
        self.files = files
        self.nodes = Self.buildTree(files)
        self.hasRegions = files.contains { $0.regions != nil }
        self.hasBranches = files.contains { $0.branches != nil }
        self.hasConditions = files.contains { $0.conditions != nil }
        self.tests = tests
        self.run = ReportHeader(
            commit: commit, subject: subject, date: date, historyPath: historyPath, icon: icon)
    }

    public var html: String {
        let header = SiteHeader(
            title: title, currentTab: .coverage, hasTestsPage: hasTestsPage, rootPath: "", run: run)
        return TemplateRenderer.embedded.renderEmbeddedPage(
            "index",
            with: [
                "pageTitle": .string(header.pageTitle),
                "stylesheetHref": .string(SiteStylesheet.fileName),
                "bodyClass": .string(bodyClasses),
                "header": header.templateValue,
                "scripts": .array(scripts.map(TemplateValue.string)),
                "metrics": .array(metricCardValues),
                "counts": .array(countCardValues),
                "hasSecondaryMetrics": .bool(!secondaryMetricCardValues.isEmpty),
                "secondaryMetrics": .array(secondaryMetricCardValues),
                "hasRegions": .bool(hasRegions),
                "hasBranches": .bool(hasBranches),
                "hasConditions": .bool(hasConditions),
                "hasOtherMetrics": .bool(hasOtherMetrics),
                "hasBaseline": .bool(comparison != nil),
                "notLatestNotice": run.notLatestNoticeValue,
                "baselineNotice": baselineNotice.map(TemplateValue.string) ?? .bool(false),
                "incompleteNotice": incompleteNoticeValue,
                "highThreshold": .string(String(thresholds.high)),
                "mediumThreshold": .string(String(thresholds.medium)),
                "nodesHtml": .string(renderNodes(nodes, depth: 0)),
            ]
        )
    }

    private var scripts: [String] {
        var result = [EmbeddedWebAssets.Scripts.indexSortFilter]
        if run.latestRunPath != nil {
            result.append(EmbeddedWebAssets.Scripts.notLatestNotice)
        }
        return result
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

    private var incompleteNoticeValue: TemplateValue {
        guard incompleteCoverage else { return .bool(false) }
        let failed = tests?.counts.failed ?? 0
        let detail: String
        if failed == 1 {
            detail = "1 test failed. No comparison with earlier runs."
        } else if failed > 1 {
            detail = "\(groupingDigits(failed)) tests failed. No comparison with earlier runs."
        } else {
            detail = "No comparison with earlier runs."
        }
        var notice: [String: TemplateValue] = ["detail": .string(detail)]
        if hasTestsPage {
            notice["testsHref"] = .string(TestsPage.sitePath)
        }
        return .object(notice)
    }

    /// Line coverage, and region coverage beside it when the export has regions.
    private var metricCardValues: [TemplateValue] {
        var metrics = [lineCardValue(LineSummary(adding: files.map(\.lines)))]
        if let regions = CoverageCount(addingPresent: files.map(\.regions)) {
            metrics.append(regionCardValue(regions))
        }
        return metrics
    }

    /// Missed lines, missed regions (with regions) and the file count.
    private var countCardValues: [TemplateValue] {
        let total = LineSummary(adding: files.map(\.lines))
        var counts = [
            Self.cardValue(
                title: "Missed lines",
                value: groupingDigits(total.count - total.covered),
                change: comparison.map { Self.missedChangeValue($0.missedLineChange(now: total)) })
        ]
        if let regions = CoverageCount(addingPresent: files.map(\.regions)) {
            counts.append(missedRegionCardValue(regions))
        }
        let newFiles = comparison.map { "\($0.newFileCount(in: files)) new since baseline" }
        counts.append(
            Self.cardValue(title: "Files", value: groupingDigits(files.count), detailText: newFiles)
        )
        return counts
    }

    private func lineCardValue(_ total: LineSummary) -> TemplateValue {
        Self.cardValue(
            title: "Line coverage",
            value: String(total.percentText.dropLast()),
            change: comparison.map { Self.pointsChangeValue($0.changeOfTotal(now: total)) },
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

    /// Branch and condition metrics, for the exports that count them.
    private var secondaryMetricCardValues: [TemplateValue] {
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
        return cards
    }

    private func metricCardValue(
        title: String, count: CoverageCount, noun: String,
        change: CoverageChange?, sparkline: String = ""
    ) -> TemplateValue {
        let detail = "\(groupingDigits(count.covered)) of \(groupingDigits(count.total)) \(noun)"
        return Self.cardValue(
            title: title,
            value: String(count.percentText.dropLast()),
            change: change.map(Self.pointsChangeValue),
            detailText: detail,
            sparkline: sparkline)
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

    /// A metric's change in percentage points; `new` has no unit.
    private static func pointsChangeValue(_ change: CoverageChange) -> TemplateValue {
        guard case .points = change else { return changeValue(change) }
        return .object([
            "style": .string(change.styleName),
            "text": .string("\(change.text) pp"),
        ])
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

        return folderNodes.sorted(by: namePrecedes) + directFiles.sorted(by: namePrecedes)
    }

    private static func namePrecedes(_ lhs: TreeNode, _ rhs: TreeNode) -> Bool {
        // Match the browser's initial lowercase UTF-16 comparison, with a stable tie order.
        let left = lhs.name.lowercased().utf16
        let right = rhs.name.lowercased().utf16
        if left.elementsEqual(right) {
            return lhs.name.utf16.lexicographicallyPrecedes(rhs.name.utf16)
        }
        return left.lexicographicallyPrecedes(right)
    }

    private func renderNodes(_ nodes: [TreeNode], depth: Int) -> String {
        let nodeValues = nodes.enumerated().map { index, node in
            nodeValue(node, depth: depth, startsOpen: depth == 0 && index == 0)
        }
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

    private func nodeValue(_ node: TreeNode, depth: Int, startsOpen: Bool) -> TemplateValue {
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
            fields["folderPath"] = .string(folder.path)
            fields["startsOpen"] = .bool(startsOpen)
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
            "barTier": .string(
                (overall?.tier(using: thresholds) ?? row.lines.tier(using: thresholds)).rawValue),
            "barWidth": .string(overall?.percentText ?? row.lines.percentText),
            "lineTier": .string(row.lines.tier(using: thresholds).rawValue),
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
                "tier": .string(regions.tier(using: thresholds).rawValue),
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
            fields["branches"] = countValue(branches)
        }
        if let conditions = row.conditions {
            fields["conditions"] = countValue(conditions)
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

    private func countValue(_ count: CoverageCount) -> TemplateValue {
        .object([
            "tier": .string(count.tier(using: thresholds).rawValue),
            "percentText": .string(count.percentText),
            "counts": .string("\(groupingDigits(count.covered))/\(groupingDigits(count.total))"),
        ])
    }
}
