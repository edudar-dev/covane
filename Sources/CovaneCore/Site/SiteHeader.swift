import Foundation

/// The top of every page: the project's name and the tabs that move between the
/// coverage report, test results and available history, then the run's commit line
/// (docs/DECISIONS.md, D4).
struct SiteHeader {
    enum Tab {
        case coverage
        case tests
        case history

        var label: String {
            switch self {
            case .coverage: "Coverage"
            case .tests: "Tests"
            case .history: "History"
            }
        }

        /// Path data on a 16 by 16 grid for the icon that replaces the word when the
        /// header is too narrow for it.
        var iconPath: String {
            switch self {
            case .coverage: "M8 2a6 6 0 1 0 6 6H8Z M10.5 1.8a5 5 0 0 1 3.7 3.7h-3.7Z"
            case .tests: "M2 8a6 6 0 1 0 12 0a6 6 0 1 0-12 0Z M5.3 8.2l1.9 1.9 3.6-3.9"
            case .history: "M2.5 8a5.5 5.5 0 1 0 1.8-4.1 M2.5 2v2.5H5 M8 5v3.2l2.2 1.4"
            }
        }
    }

    /// The project's name, shown as given.
    let title: String
    let currentTab: Tab
    /// The Tests tab is left out when the site has no tests page to link.
    let hasTestsPage: Bool
    /// The path from the page's folder back to the site's root: empty beside the index,
    /// `../` one folder down.
    let rootPath: String
    /// Overrides the Tests tab destination when it points to a different run folder than
    /// `rootPath` (for example, on History when the latest tests and coverage runs differ).
    var testsHref: String?

    var run = ReportHeader()

    /// Maximum length of the commit subject shown in `<title>`.
    static let maxTitleSubjectLength = 50

    /// The HTML `<title>` for a top-level tab page, including the active tab and any
    /// commit context.
    var pageTitle: String {
        pageTitleParts.joined(separator: " · ")
    }

    /// The HTML `<title>` for a subpage under the active tab (such as a source file).
    func pageTitle(for item: String) -> String {
        ([item] + pageTitleParts).joined(separator: " · ")
    }

    /// The heading and the tabs, for the page to put at the top of its `<header>`.
    var html: String {
        TemplateRenderer.embedded.renderEmbedded("partials/site-header", with: templateValue)
    }

    /// The narrow line below the masthead: short commit, subject and build time. Empty
    /// when the run has none of them.
    var bylineHTML: String {
        TemplateRenderer.embedded.renderEmbedded("partials/run-byline", with: templateValue)
    }

    var templateValue: TemplateValue {
        var tabs: [TemplateValue] = [
            tabValue(
                .coverage, label: Tab.coverage.label, href: rootPath + IndexPage.sitePath)
        ]
        if hasTestsPage {
            tabs.append(
                tabValue(
                    .tests, label: Tab.tests.label,
                    href: testsHref ?? (rootPath + TestsPage.sitePath)))
        }
        if let historyPath = run.historyPath {
            let href = currentTab == .history ? "index.html" : rootPath + historyPath
            tabs.append(tabValue(.history, label: Tab.history.label, href: href))
        }
        var fields: [String: TemplateValue] = [
            "title": .string(title),
            "tabs": .array(tabs),
            "fitScript": .string(EmbeddedWebAssets.Scripts.headerFit),
        ]
        if let icon = run.icon { fields["icon"] = .string(icon.dataURL) }
        if let byline = bylineValue {
            fields["byline"] = byline
        }
        return .object(fields)
    }

    private var shortCommit: String? {
        run.commit.map { String($0.prefix(PublishedLayout.shortCommitLength)) }
    }

    /// The fields of the byline that exist; nil when none do, so the line is left out.
    private var bylineValue: TemplateValue? {
        var fields: [String: TemplateValue] = [:]
        if let commit = shortCommit, !commit.isEmpty {
            fields["commit"] = .string(commit)
        }
        if let subject = run.subject?.trimmingCharacters(in: .whitespacesAndNewlines),
            !subject.isEmpty
        {
            fields["subject"] = .string(subject)
        }
        if let date = run.date {
            let iso = date.formatted(.iso8601)
            fields["time"] = .object([
                "iso": .string(iso), "text": .string(Self.timestampText(iso: iso)),
                "script": .string(EmbeddedWebAssets.Scripts.localDates),
            ])
        }
        return fields.isEmpty ? nil : .object(fields)
    }

    private static let monthAbbreviations = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ]

    /// `17 Dec 2026 · 04:26 UTC`, from the ISO 8601 text, which is always UTC. Written by
    /// hand so the text doesn't depend on the builder's locale or time zone, and shows the
    /// ISO text itself if that ever isn't `yyyy-MM-ddTHH:mm:ssZ`.
    private static func timestampText(iso: String) -> String {
        let halves = iso.split(separator: "T")
        let day = halves.first?.split(separator: "-").compactMap { Int($0) } ?? []
        guard halves.count == 2, day.count == 3, (1...12).contains(day[1]) else { return iso }
        let clock = halves[1].prefix(5)
        return "\(day[2]) \(monthAbbreviations[day[1] - 1]) \(day[0]) · \(clock) UTC"
    }

    private var pageTitleParts: [String] {
        var parts = [currentTab.label]
        if let titleRunText {
            parts.append(titleRunText)
        }
        parts.append(title)
        return parts
    }

    private var titleRunText: String? {
        let truncatedSubject = run.subject.flatMap(Self.truncateTitleSubject)
        let parts = [shortCommit, truncatedSubject].compactMap { $0 }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func truncateTitleSubject(_ subject: String) -> String? {
        let firstLine = subject.split(whereSeparator: \.isNewline).first.map(String.init) ?? ""
        let trimmed = firstLine.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        guard trimmed.count > maxTitleSubjectLength else { return trimmed }
        var prefix = String(trimmed.prefix(maxTitleSubjectLength - 1))
        while prefix.last?.isWhitespace == true {
            prefix.removeLast()
        }
        return "\(prefix)…"
    }

    private func tabValue(_ tab: Tab, label: String, href: String) -> TemplateValue {
        .object([
            "href": .string(href),
            "label": .string(label),
            "iconPath": .string(tab.iconPath),
            "isCurrent": .bool(tab == currentTab),
        ])
    }
}
