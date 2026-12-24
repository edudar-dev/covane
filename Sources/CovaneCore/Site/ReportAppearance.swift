import Foundation

/// Report appearance supplied by a settings file and overridden by command-line options.
public struct ReportAppearance: Sendable {
    private struct Settings: Decodable {
        var coverageThresholds: CoverageThresholds?
        var hue: Double?
        var icon: String?
        var light: [String: String]?
        var dark: [String: String]?
    }

    /// The colours the rest of the palette is mixed from, each with its custom property.
    private static let brandRoles = [
        "page": "bg", "surface": "surface", "code": "code-bg", "text": "fg", "link": "accent",
    ]

    /// The coverage, change and series colours, each with the custom properties it replaces:
    /// a tier's are the one for its numbers, then the one for its bars.
    private static let reportRoles = [
        "high": ["hit", "hit-mark"], "partial": ["partial", "partial-mark"],
        "low": ["miss", "miss-mark"], "increase": ["increase"], "decrease": ["decrease"],
        "lines": ["series-lines"], "regions": ["series-regions"],
        "branches": ["series-branches"], "conditions": ["series-conditions"],
    ]

    /// Valid colour roles in display order (brand, coverage tier, change, series).
    static let roleNames = [
        "page", "surface", "code", "text", "link",
        "high", "partial", "low",
        "increase", "decrease",
        "lines", "regions", "branches", "conditions",
    ]

    public static let usage = """
        Branding: [--config <file>] [--hue <degrees>] [--icon <svg file>]
                  [--light-<role> <#RRGGBB>] [--dark-<role> <#RRGGBB>]
                  <role> is page, surface, code, text, link, high, partial, low,
                  increase, decrease, lines, regions, branches or conditions
        """

    public static let optionKeys = Set(
        ["hue", "icon"]
            + ["light", "dark"].flatMap { theme in
                roleNames.map { "\(theme)-\($0)" }
            })

    public let stylesheet: String

    /// Colours the project chose that will be hard to read; the report is built anyway.
    public let warnings: [String]

    public let thresholds: CoverageThresholds

    /// The project's hue as CSS and JSON write it.
    private let degrees: String?

    private let palettes: [ThemePalette]

    public let icon: ReportIcon?

    public enum IconSource {
        case option(String)
        case settings(String)
    }

    /// The reader loads the effective icon relative to the source of its path.
    public init(
        settings: Data? = nil, overrides: [String: String] = [:],
        readIcon: (IconSource) throws -> Data = { _ in throw AppearanceError.invalidSVG }
    ) throws {
        let file = try settings.map { try JSONDecoder().decode(Settings.self, from: $0) }
        thresholds = file?.coverageThresholds ?? .defaults
        let iconSource =
            overrides["icon"].map(IconSource.option) ?? file?.icon.map(IconSource.settings)
        icon = try iconSource.map { try ReportIcon(svg: readIcon($0)) }
        let hue = try Self.hue(file?.hue, override: overrides["hue"])
        let light = try Self.colours(file?.light ?? [:], theme: "light", overrides: overrides)
        let dark = try Self.colours(file?.dark ?? [:], theme: "dark", overrides: overrides)
        degrees = hue.map { $0.rounded() == $0 ? String(Int($0)) : String($0) }
        var css = SiteStylesheet.contents
        if let degrees {
            css += "\n:root { --brand-hue: \(degrees); }\n"
        }
        palettes = [("light", light), ("dark", dark)].map { theme, colours in
            ThemePalette(theme: theme, hue: hue ?? ThemePalette.defaultHue, chosen: colours)
        }
        css += palettes.map(Self.rule(for:)).joined()
        warnings = palettes.flatMap(\.warnings)
        stylesheet = css
    }

    /// Where no series colour Covane can choose is apart from everything, for the series
    /// these runs record. Empty otherwise, and for colours the project set.
    public func seriesWarnings(for runs: [RunTotals]) -> [String] {
        let recorded = CoverageTrend(runs: runs).recordedSeries
        return palettes.flatMap { $0.seriesWarnings(recorded: recorded) }
    }

    /// `seriesWarnings` as runs that record every series would get them, for `covane colors`,
    /// which reads no run.
    public var seriesWarningsIfAllRecorded: [String] {
        palettes.flatMap { $0.seriesWarnings(recorded: Set(ThemePalette.series)) }
    }

    /// A settings file of `hue`, `light` and `dark` that gives this stylesheet's colours.
    public var settingsBlock: String {
        let hueMember = degrees.map { ["  \"hue\": \($0)"] } ?? []
        // Roles are known names and colours validated `#RRGGBB`, so nothing needs escaping.
        let themes = palettes.map { palette in
            let colours = palette.settable.sorted(by: { $0.key < $1.key })
                .map { "    \"\($0.key)\": \"\($0.value)\"" }
            return "  \"\(palette.theme)\": {\n\(colours.joined(separator: ",\n"))\n  }"
        }
        return "{\n\((hueMember + themes).joined(separator: ",\n"))\n}"
    }

    /// Says which fitted colours `settingsBlock` cannot hold.
    public var settingsBlockNotes: [String] { palettes.flatMap(\.unsettableNotes) }

    /// CLI colour and hue errors are usage errors; reading settings or icons happens later.
    public static func validateOptions(_ overrides: [String: String]) throws {
        _ = try hue(nil, override: overrides["hue"])
        _ = try colours([:], theme: "light", overrides: overrides)
        _ = try colours([:], theme: "dark", overrides: overrides)
    }

    private static func hue(_ file: Double?, override: String?) throws -> Double? {
        let value: Double?
        if let override {
            guard let parsed = Double(override) else { throw AppearanceError.invalidHue }
            value = parsed
        } else {
            value = file
        }
        guard let value else { return nil }
        guard value.isFinite, (0..<360).contains(value) else { throw AppearanceError.invalidHue }
        return value
    }

    /// The theme's colours by role, with options over the settings file, once all are valid.
    private static func colours(
        _ file: [String: String], theme: String, overrides: [String: String]
    ) throws -> [String: String] {
        var colours = file
        for role in roleNames {
            if let value = overrides["\(theme)-\(role)"] { colours[role] = value }
        }
        for (role, value) in colours.sorted(by: { $0.key < $1.key }) {
            let isBrand = brandRoles[role] != nil
            guard isBrand || reportRoles[role] != nil else {
                throw AppearanceError.unknownRole("\(theme)-\(role)")
            }
            guard let luminance = ReportColour(hex: value)?.luminance else {
                throw AppearanceError.invalidColour("\(theme)-\(role)")
            }
            guard !isBrand || isReadable(luminance, as: role, theme: theme) else {
                throw AppearanceError.insufficientContrast("\(theme)-\(role)")
            }
        }
        return colours
    }

    /// Keeps custom backgrounds and foregrounds within the contrast envelope of the fixed
    /// semantic colours and the default tokens in each theme.
    private static func isReadable(_ luminance: Double, as role: String, theme: String) -> Bool {
        let minimumLightBackgroundLuminance = 0.90
        let maximumDarkBackgroundLuminance = 0.025
        let maximumLightTextLuminance = 0.045
        let minimumDarkTextLuminance = 0.72
        let maximumLightLinkLuminance = 0.10
        let minimumDarkLinkLuminance = 0.50
        let isLight = theme == "light"
        // Text needs extra contrast over source target, missed and selection tints.
        // Links are not drawn on those code backgrounds.
        switch role {
        case "text":
            return isLight
                ? luminance <= maximumLightTextLuminance : luminance >= minimumDarkTextLuminance
        case "link":
            return isLight
                ? luminance <= maximumLightLinkLuminance : luminance >= minimumDarkLinkLuminance
        default:
            return isLight
                ? luminance >= minimumLightBackgroundLuminance
                : luminance <= maximumDarkBackgroundLuminance
        }
    }

    /// The rule that puts a theme's colours over the stylesheet's, or nothing without any.
    private static func rule(for palette: ThemePalette) -> String {
        let colours = palette.chosen
        var declarations = colours.sorted(by: { $0.key < $1.key }).flatMap { role, value in
            let tokens = brandRoles[role].map { [$0] } ?? reportRoles[role] ?? []
            return tokens.map { "  --\($0): \(value);" }
        }
        declarations += palette.fitted.sorted(by: { $0.key < $1.key }).flatMap { role, colour in
            zip(reportRoles[role] ?? [], [colour.text, colour.mark]).map {
                "  --\($0): \($1.hex);"
            }
        }
        let defaults = ThemePalette.defaults(for: palette.theme)
        let replaced = palette.automatic.filter { $0.value.hex != defaults[$0.key] }
        declarations += replaced.sorted(by: { $0.key < $1.key }).flatMap { role, colour in
            (reportRoles[role] ?? []).map { "  --\($0): \(colour.hex);" }
        }
        guard !declarations.isEmpty else { return "" }
        // Mixes of the brand colours, kept closer to them than the defaults are so that a
        // custom scheme stays readable.
        if colours.keys.contains(where: { brandRoles[$0] != nil }) {
            declarations += [
                "    --muted: color-mix(in oklab, var(--fg) 90%, var(--bg));",
                "    --highlight: color-mix(in oklab, var(--accent) 4%, var(--bg));",
                "    --neutral: color-mix(in oklab, var(--fg) 4%, var(--bg));",
                "    --gutter: color-mix(in oklab, var(--fg) 4%, var(--code-bg));",
                "    --selection: color-mix(in oklab, var(--accent) 6%, var(--bg));",
                "    --code-hover: color-mix(in oklab, var(--accent) 4%, var(--code-bg));",
                "    --code-target: color-mix(in oklab, var(--accent) 6%, var(--code-bg));",
                "    --source-selection: color-mix(in oklab, var(--accent) 5%, transparent);",
            ]
        }
        return """

            @media (prefers-color-scheme: \(palette.theme)) {
              :root {
            \(declarations.joined(separator: "\n"))
              }
            }

            """
    }
}

public enum AppearanceError: Error, Equatable, LocalizedError, CustomStringConvertible {
    case invalidSVG
    case invalidHue
    case unknownRole(String)
    case invalidColour(String)
    case insufficientContrast(String)

    public var errorDescription: String? { description }

    public var description: String {
        switch self {
        case .invalidSVG:
            "The report icon must be a well-formed UTF-8 SVG with an SVG namespace and no DOCTYPE."
        case .invalidHue: "Hue must be a number from 0 up to 360 degrees."
        case .unknownRole(let role):
            "Unknown colour role \(role). Valid roles are \(ReportAppearance.roleNames.joined(separator: ", "))."
        case .invalidColour(let role): "\(role) must be a six-digit hexadecimal colour (#RRGGBB)."
        case .insufficientContrast(let role):
            "\(role) does not provide enough contrast in its theme."
        }
    }
}
