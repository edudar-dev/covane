import Foundation
import Testing

@testable import CovaneCore

@Suite struct SettingsBlockTests {
    private struct Block: Decodable {
        var hue: Double?
        var light: [String: String]
        var dark: [String: String]
    }

    /// Pages tinted enough that the tiers are fitted to them.
    private static let lightTint = "#fff8c5"
    private static let darkTint = "#002a10"

    private func block(_ appearance: ReportAppearance) throws -> Block {
        try JSONDecoder().decode(Block.self, from: Data(appearance.settingsBlock.utf8))
    }

    /// Every custom property as a page in `theme` ends up with it.
    private func properties(_ appearance: ReportAppearance, theme: String) -> [String: String] {
        let css = appearance.stylesheet.replacing(/\/\*[\s\S]*?\*\//, with: "")
        var properties: [String: String] = [:]
        var selectors: [String] = []
        var text = ""
        for character in css {
            guard "{};".contains(character) else {
                text.append(character)
                continue
            }
            let parts = text.split(separator: ":", maxSplits: 1).map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let applies =
                selectors.last == ":root"
                && selectors.dropLast().allSatisfy { $0.contains("color-scheme: \(theme)") }
            if character != "{", applies, parts.count == 2 {
                properties[parts[0]] = parts[1]
            }
            if character == "{" {
                selectors.append(text.trimmingCharacters(in: .whitespacesAndNewlines))
            } else if character == "}" {
                _ = selectors.popLast()
            }
            text = ""
        }
        return properties
    }

    @Test func aDefaultReportsBlockHoldsTheSeriesColoursOfBothThemes() throws {
        let expected = """
            {
              "light": {
                "branches": "#088298",
                "lines": "#6a4fc0",
                "regions": "#c84b9b"
              },
              "dark": {
                "branches": "#3dd2f1",
                "lines": "#8f7ae6",
                "regions": "#e06aae"
              }
            }
            """
        #expect(try ReportAppearance().settingsBlock == expected)
    }

    @Test func theBlockHoldsTheProjectsColoursAsWrittenWithOptionsWinning() throws {
        let settings = Data(##"{"light":{"link":"#651a60","high":"#0B6B50"}}"##.utf8)
        let block = try block(
            ReportAppearance(settings: settings, overrides: ["dark-decrease": "#FF0000"]))
        #expect(block.light["link"] == "#651a60")
        #expect(block.light["high"] == "#0B6B50")
        #expect(block.dark["decrease"] == "#FF0000")
        #expect(block.hue == nil)
    }

    @Test func theBlockHoldsTheHue() throws {
        let appearance = try ReportAppearance(
            settings: Data(#"{"hue":320}"#.utf8), overrides: ["hue": "80.5"])
        #expect(try block(appearance).hue == 80.5)
    }

    @Test func aSeriesDefaultThatGivesWayShowsItsReplacement() throws {
        let violet = "#6a4fc0"
        let block = try block(ReportAppearance(overrides: ["light-high": violet]))
        #expect(block.light["lines"] != nil)
        #expect(block.light["lines"] != violet)
    }

    @Test func aTintedDarkPagesFittedTiersAreInTheBlock() throws {
        let appearance = try ReportAppearance(overrides: ["dark-page": Self.darkTint])
        let dark = try block(appearance).dark
        let properties = properties(appearance, theme: "dark")
        #expect(dark["high"] == properties["--hit"])
        #expect(dark["partial"] == properties["--partial"])
        #expect(dark["low"] == properties["--miss"])
        #expect(appearance.settingsBlockNotes.isEmpty)
    }

    @Test func aTintedLightPagesFittedTiersAreNotedWithBothTheirColours() throws {
        let appearance = try ReportAppearance(overrides: ["light-page": Self.lightTint])
        let light = try block(appearance).light
        #expect(light["high"] == nil && light["partial"] == nil && light["low"] == nil)
        let properties = properties(appearance, theme: "light")
        let numbers = try #require(properties["--hit"])
        let bars = try #require(properties["--hit-mark"])
        #expect(appearance.settingsBlockNotes.count == 3)
        #expect(
            appearance.settingsBlockNotes.first
                == "light-high is fitted to the page and left out of the block, as its numbers "
                + "(\(numbers)) and bars (\(bars)) differ; setting light-high colours both.")
    }

    @Test(arguments: [
        [:], ["hue": "100"],
        ["light-page": lightTint, "dark-page": darkTint],
        ["light-high": "#1668dc", "light-low": "#c84b9b", "dark-conditions": "#8f7ae6"],
        [
            "hue": "0.5", "light-link": "#651a60", "light-text": "#101010",
            "dark-page": darkTint, "dark-increase": "#123456",
        ],
    ])
    func theBlockAsTheOnlySettingsGivesTheSameColours(overrides: [String: String]) throws {
        let original = try ReportAppearance(overrides: overrides)
        let pasted = try ReportAppearance(settings: Data(original.settingsBlock.utf8))
        for theme in ["light", "dark"] {
            #expect(properties(pasted, theme: theme) == properties(original, theme: theme))
        }
    }

    /// Fitted tiers are not checked until a settings file names them.
    @Test func aPastedFittedTierTooLikeTheLinkIsWarnedAboutForTheFirstTime() throws {
        let original = try ReportAppearance(overrides: ["hue": "40", "dark-page": "#281f29"])
        let pasted = try ReportAppearance(settings: Data(original.settingsBlock.utf8))
        #expect(original.warnings.isEmpty)
        #expect(pasted.warnings == ["dark-link and dark-low are too alike to tell apart."])
    }

    @Test func everySeriesIsTakenAsRecordedForWarnings() throws {
        let appearance = try ReportAppearance(overrides: [
            "light-high": "#1668dc", "light-low": "#c84b9b",
        ])
        #expect(
            appearance.seriesWarningsIfAllRecorded == [
                "the automatic light-branches is too like light-high, "
                    + "counting colour-blind vision; set light-branches."
            ])
    }
}
