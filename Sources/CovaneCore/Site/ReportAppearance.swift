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

    private static let roles = [
        "page": "bg", "surface": "surface", "code": "code-bg", "text": "fg", "link": "accent",
    ]

    public static let usage = """
        Branding: [--config <file>] [--hue <degrees>] [--icon <svg file>]
                  [--light-page <#RRGGBB>] [--light-surface <#RRGGBB>] [--light-code <#RRGGBB>]
                  [--light-text <#RRGGBB>] [--light-link <#RRGGBB>]
                  [--dark-page <#RRGGBB>] [--dark-surface <#RRGGBB>] [--dark-code <#RRGGBB>]
                  [--dark-text <#RRGGBB>] [--dark-link <#RRGGBB>]
        """

    public static let optionKeys = Set(
        ["hue", "icon"]
            + ["light", "dark"].flatMap { theme in
                roles.keys.map { "\(theme)-\($0)" }
            })

    public let stylesheet: String

    public let thresholds: CoverageThresholds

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
        let light = try Self.tokens(file?.light ?? [:], theme: "light", overrides: overrides)
        let dark = try Self.tokens(file?.dark ?? [:], theme: "dark", overrides: overrides)
        var css = SiteStylesheet.contents
        if let hue {
            css += "\n:root { --brand-hue: \(hue); }\n"
        }
        for (theme, tokens) in [("light", light), ("dark", dark)] where !tokens.isEmpty {
            css += """

                @media (prefers-color-scheme: \(theme)) {
                  :root {
                \(tokens)
                    --muted: color-mix(in oklab, var(--fg) 90%, var(--bg));
                    --highlight: color-mix(in oklab, var(--accent) 4%, var(--bg));
                    --neutral: color-mix(in oklab, var(--fg) 4%, var(--bg));
                    --gutter: color-mix(in oklab, var(--fg) 4%, var(--code-bg));
                    --selection: color-mix(in oklab, var(--accent) 6%, var(--bg));
                    --code-hover: color-mix(in oklab, var(--accent) 4%, var(--code-bg));
                    --code-target: color-mix(in oklab, var(--accent) 6%, var(--code-bg));
                    --source-selection: color-mix(in oklab, var(--accent) 5%, transparent);
                  }
                }

                """
        }
        stylesheet = css
    }

    /// CLI colour and hue errors are usage errors; reading settings or icons happens later.
    public static func validateOptions(_ overrides: [String: String]) throws {
        _ = try hue(nil, override: overrides["hue"])
        _ = try tokens([:], theme: "light", overrides: overrides)
        _ = try tokens([:], theme: "dark", overrides: overrides)
    }

    private static func hue(_ file: Double?, override: String?) throws -> String? {
        let value: Double?
        if let override {
            guard let parsed = Double(override) else { throw AppearanceError.invalidHue }
            value = parsed
        } else {
            value = file
        }
        guard let value else { return nil }
        guard value.isFinite, (0..<360).contains(value) else { throw AppearanceError.invalidHue }
        return value.rounded() == value ? String(Int(value)) : String(value)
    }

    private static func tokens(
        _ file: [String: String], theme: String, overrides: [String: String]
    ) throws -> String {
        var colours = file
        for role in roles.keys {
            if let value = overrides["\(theme)-\(role)"] { colours[role] = value }
        }
        let minimumLightBackgroundLuminance = 0.90
        let maximumDarkBackgroundLuminance = 0.025
        let maximumLightTextLuminance = 0.045
        let minimumDarkTextLuminance = 0.72
        let maximumLightLinkLuminance = 0.10
        let minimumDarkLinkLuminance = 0.50
        return try colours.sorted(by: { $0.key < $1.key }).map { role, value in
            guard let token = roles[role], let luminance = luminance(value) else {
                throw AppearanceError.invalidColour("\(theme)-\(role)")
            }
            // Keep custom backgrounds and foregrounds within the contrast envelope of
            // the fixed semantic colours and the default tokens in each theme.
            let background = ["page", "surface", "code"].contains(role)
            // Text needs extra contrast over source target, missed and selection tints.
            // Links are not drawn on those code backgrounds.
            let readable: Bool
            if background {
                readable =
                    theme == "light"
                    ? luminance >= minimumLightBackgroundLuminance
                    : luminance <= maximumDarkBackgroundLuminance
            } else if role == "text" {
                readable =
                    theme == "light"
                    ? luminance <= maximumLightTextLuminance : luminance >= minimumDarkTextLuminance
            } else {
                readable =
                    theme == "light"
                    ? luminance <= maximumLightLinkLuminance : luminance >= minimumDarkLinkLuminance
            }
            guard readable else { throw AppearanceError.insufficientContrast("\(theme)-\(role)") }
            return "  --\(token): \(value);"
        }.joined(separator: "\n")
    }

    private static func luminance(_ hex: String) -> Double? {
        guard hex.count == 7, hex.first == "#",
            hex.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit }),
            let packed = UInt32(hex.dropFirst(), radix: 16)
        else { return nil }
        let channels = [16, 8, 0].map { shift in Double((packed >> shift) & 255) / 255 }
        let linear = channels.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return zip(linear, [0.2126, 0.7152, 0.0722]).reduce(0) { $0 + $1.0 * $1.1 }
    }
}

public enum AppearanceError: Error, LocalizedError, CustomStringConvertible {
    case invalidSVG
    case invalidHue
    case invalidColour(String)
    case insufficientContrast(String)

    public var errorDescription: String? { description }

    public var description: String {
        switch self {
        case .invalidSVG:
            "The report icon must be a well-formed UTF-8 SVG with an SVG namespace and no DOCTYPE."
        case .invalidHue: "Hue must be a number from 0 up to 360 degrees."
        case .invalidColour(let role): "\(role) must be a six-digit hexadecimal colour (#RRGGBB)."
        case .insufficientContrast(let role):
            "\(role) does not provide enough contrast in its theme."
        }
    }
}
