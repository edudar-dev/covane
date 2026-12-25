import Foundation

/// The coverage page of one source file: its code, line by line, marked with what ran.
public struct SourcePage: Sendable {
    /// The file's path below the sources folder, such as `Kit/File.swift`.
    public let relativePath: String
    private let thresholds: CoverageThresholds
    private let run: ReportHeader
    private let siteTitle: String
    private let hasTestsPage: Bool
    private let incompleteCoverage: Bool
    private let sourceLines: [Substring]
    private let coverage: [LineCoverage]
    private let regions: CoverageCount?

    /// - Parameters:
    ///   - siteTitle: the site's name, shown as given after the path in the page's title.
    ///   - hasTestsPage: whether the site has a test results page, so the header shows its tab.
    ///   - regions: the file's region counts, shown in the header; nil when the export
    ///     has none.
    ///   - run: shared commit, subject and optional History destination.
    ///   - source: the file's text as it was when the tests ran.
    ///   - coverage: one entry per line of `source`, from `LineCoverage.lines(from:lineCount:)`
    ///     with `SourcePage.lineCount(of: source)`. Lines without an entry show as not code.
    public init(
        relativePath: String, siteTitle: String, hasTestsPage: Bool, source: String,
        coverage: [LineCoverage], regions: CoverageCount? = nil, run: ReportHeader = ReportHeader(),
        thresholds: CoverageThresholds = .defaults, incompleteCoverage: Bool = false
    ) {
        self.thresholds = thresholds
        self.run = run
        self.regions = regions
        self.relativePath = relativePath
        self.siteTitle = siteTitle
        self.hasTestsPage = hasTestsPage
        self.incompleteCoverage = incompleteCoverage
        self.sourceLines = Self.lines(of: source)
        self.coverage = coverage
    }

    /// The number of lines in `source`; a final line break doesn't start another line.
    public static func lineCount(of source: String) -> Int {
        lines(of: source).count
    }

    private static func lines(of source: String) -> [Substring] {
        var lines =
            source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
        if lines.last?.isEmpty == true {
            lines.removeLast()
        }
        return lines
    }

    /// Where the page goes, relative to the site's root: `coverage/<relativePath>.html`.
    public var sitePath: String {
        Self.sitePath(for: relativePath)
    }

    static func sitePath(for relativePath: String) -> String {
        "coverage/\(relativePath).html"
    }

    /// The whole page. Links to the stylesheet and the tabs are relative, so the site
    /// works from any folder or host.
    public var html: String {
        let root = String(repeating: "../", count: sitePath.split(separator: "/").count - 1)
        let header = SiteHeader(
            title: siteTitle, currentTab: .coverage, hasTestsPage: hasTestsPage, rootPath: root,
            run: run)
        let marks = minimapMarkValues
        var context: [String: TemplateValue] = [
            "pageTitle": .string(header.pageTitle(for: relativePath)),
            "stylesheetHref": .string("\(root)\(SiteStylesheet.fileName)"),
            // Pages with gaps leave room below the file to scroll the last one to the top.
            "bodyClass": .string(marks.isEmpty ? "source-page" : "source-page has-gaps"),
            "header": header.templateValue,
            "headerExtra": .string(headerExtraMarkup(rootPath: root)),
            "toolbar": .string(gapNavigationMarkup(gapCount: marks.count)),
            "scripts": .array([.string(EmbeddedWebAssets.Scripts.sourceNavigation)]),
            "rows": .array(rowValues),
            "lineDigits": .string(String(String(sourceLines.count).count)),
        ]
        if !marks.isEmpty {
            context["afterMain"] = .string(
                TemplateRenderer.embedded.renderEmbedded(
                    "partials/source-minimap", with: ["marks": .array(marks)]))
        }
        return TemplateRenderer.embedded.renderEmbeddedPage("source", with: context)
    }

    private func headerExtraMarkup(rootPath: String) -> String {
        let summary = LineSummary(lines: coverage)
        let missed = coverage.count { $0.state == .missed }
        let partly = coverage.count { $0.state == .partlyCovered }
        let (directory, fileName) = Self.splitPath(relativePath)
        var context: [String: TemplateValue] = [
            "indexHref": .string(rootPath + IndexPage.sitePath),
            "directory": .string(directory),
            "fileName": .string(fileName),
            "summaryTier": .string(summary.tier(using: thresholds).rawValue),
            "summaryPercentText": .string(summary.percentText),
            "summaryCovered": .string(groupingDigits(summary.covered)),
            "summaryTotal": .string(groupingDigits(summary.count)),
            "missedLines": .string(groupingDigits(missed)),
            "partlyLines": .string(groupingDigits(partly)),
        ]
        if incompleteCoverage {
            var notice: [String: TemplateValue] = [:]
            if hasTestsPage {
                notice["testsHref"] = .string(rootPath + TestsPage.sitePath)
            }
            context["incompleteNotice"] = .object(notice)
        }
        if let regions {
            context["regions"] = .object([
                "tier": .string(regions.tier(using: thresholds).rawValue),
                "percentText": .string(regions.percentText),
                "covered": .string(groupingDigits(regions.covered)),
                "total": .string(groupingDigits(regions.total)),
                "missed": .string(groupingDigits(regions.total - regions.covered)),
            ])
        }
        return TemplateRenderer.embedded.renderEmbedded(
            "partials/source-header", with: .object(context))
    }

    /// The folders of `path` with their trailing slash, and the file's own name.
    private static func splitPath(_ path: String) -> (directory: String, fileName: String) {
        guard let slash = path.lastIndex(of: "/") else { return ("", path) }
        return (String(path[...slash]), String(path[path.index(after: slash)...]))
    }

    /// The previous and next gap controls. They stay hidden until the page's script runs,
    /// since without it only the minimap's links can move between gaps.
    private func gapNavigationMarkup(gapCount: Int) -> String {
        var context: [String: TemplateValue] = ["label": .string(Self.gapLabel(count: gapCount))]
        if gapCount > 0 {
            context["hasGaps"] = .bool(true)
        }
        return TemplateRenderer.embedded.renderEmbedded(
            "partials/source-gaps", with: .object(context))
    }

    private static func gapLabel(count: Int) -> String {
        switch count {
        case 0: "No gaps"
        case 1: "1 gap"
        default: "\(groupingDigits(count)) gaps"
        }
    }

    private var rowValues: [TemplateValue] {
        sourceLines.indices.map { index in
            let line = lineCoverage(at: index)
            var fields: [String: TemplateValue] = [
                "number": .string(String(index + 1)),
                "rowClass": .string(Self.rowClass(of: line.state)),
                "codeHTML": .string(
                    Self.codeMarkup(sourceLines[index], missedSpans: line.missedSpans)),
            ]
            switch Self.countDisplay(line.count) {
            case .empty:
                fields["countText"] = .string("")
            case .overflowed:
                fields["countTitle"] = .string("The counter overflowed")
                fields["countText"] = .string("")
            case .value(let text):
                fields["countText"] = .string(text)
            }
            return .object(fields)
        }
    }

    private func lineCoverage(at index: Int) -> LineCoverage {
        index < coverage.count ? coverage[index] : LineCoverage(state: .notCode, count: nil)
    }

    /// A mark down the right edge for each gap: a run of missed or partly covered lines, placed
    /// and sized by where the run sits in the file; red if any line in it never ran.
    private var minimapMarkValues: [TemplateValue] {
        let total = sourceLines.count
        var marks: [TemplateValue] = []
        var index = 0
        while index < total {
            let start = index
            var isAnyLineMissed = false
            while index < total, lineCoverage(at: index).isMiss {
                isAnyLineMissed = isAnyLineMissed || lineCoverage(at: index).state == .missed
                index += 1
            }
            guard index > start else {
                index += 1
                continue
            }
            let style = String(
                format: "top: %.2f%%; height: %.2f%%", Double(start) * 100 / Double(total),
                Double(index - start) * 100 / Double(total))
            marks.append([
                "state": .string(isAnyLineMissed ? "missed" : "partly"),
                "startLine": .string(String(start + 1)),
                "style": .string(style),
            ])
        }
        return marks
    }

    private static func rowClass(of state: LineState) -> String {
        switch state {
        case .notCode: "plain"
        case .covered: "covered"
        case .partlyCovered: "partly"
        case .missed: "missed"
        }
    }

    private enum CountDisplay {
        case empty
        case overflowed
        case value(String)
    }

    /// llvm-cov clamps a counter that wrapped around to `Int64.max` (docs/DECISIONS.md,
    /// D2); printing it would only mislead.
    private static func countDisplay(_ count: UInt64?) -> CountDisplay {
        guard let count else { return .empty }
        guard count < UInt64(Int64.max) else { return .overflowed }
        return .value(shortened(count))
    }

    private static func shortened(_ count: UInt64) -> String {
        guard count >= 10_000 else { return String(count) }
        for (scale, unit) in [(1e9, "G"), (1e6, "M"), (1e3, "k")] where Double(count) >= scale {
            let value = Double(count) / scale
            return String(format: value < 100 ? "%.1f%@" : "%.0f%@", value, unit)
        }
        return String(count)
    }

    /// llvm-cov's columns count UTF-8 bytes, so spans are cut in bytes, not characters.
    private static func codeMarkup(_ line: Substring, missedSpans: [ColumnSpan]) -> String {
        let bytes = Array(line.utf8)
        func text(_ range: Range<Int>) -> String {
            escapingHTML(String(decoding: bytes[range], as: UTF8.self))
        }
        var markup = ""
        var cursor = 0
        for span in missedSpans {
            let start = min(max(span.start - 1, cursor), bytes.count)
            let end = min(max((span.end ?? bytes.count + 1) - 1, start), bytes.count)
            markup +=
                text(cursor..<start) + #"<span class="unrun">"# + text(start..<end) + "</span>"
            cursor = end
        }
        return markup + text(cursor..<bytes.count)
    }
}

extension LineCoverage {
    fileprivate var isMiss: Bool { state == .missed || state == .partlyCovered }
}
