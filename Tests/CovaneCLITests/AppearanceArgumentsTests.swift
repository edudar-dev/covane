import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct AppearanceArgumentsTests {
    @Test func explicitSettingsFileAndCommandOptionsMerge() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let config = folder.appendingPathComponent(".covane.json")
        try Data(##"{"hue":320,"dark":{"page":"#181018"}}"##.utf8).write(to: config)
        let arguments = try AppearanceArguments([
            "--config", config.path, "--hue", "80", "--output", "site",
            "--light-page", "#fffafa", "--title", "--hue",
        ])
        #expect(arguments.commandArguments == ["--output", "site", "--title", "--hue"])
        let css = try arguments.load().stylesheet
        #expect(css.contains("--brand-hue: 80;"))
        #expect(css.contains("--bg: #fffafa"))
        #expect(css.contains("--bg: #181018"))
    }

    @Test func reportColourOptionsAreTakenFromTheCommandArguments() throws {
        let arguments = try AppearanceArguments([
            "--dark-increase", "#123456", "--output", "site", "--light-conditions", "#654321",
        ])
        #expect(arguments.commandArguments == ["--output", "site"])
        let css = try arguments.load().stylesheet
        #expect(css.contains("--increase: #123456;"))
        #expect(css.contains("--series-conditions: #654321;"))
    }

    @Test func loadingSettingsReportsEveryColourWarning() throws {
        let arguments = try AppearanceArguments([
            "--light-high", "#ffffff", "--dark-low", "#000000",
        ])
        var reported: [String] = []
        let appearance = try arguments.load { reported.append($0) }
        #expect(reported == appearance.warnings)
        #expect(reported.contains { $0.hasPrefix("light-high is too faint") })
        #expect(reported.contains { $0.hasPrefix("dark-low is too faint") })
    }

    @Test func fileIconIsRelativeToSettingsAndCLIIconWins() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let config = folder.appendingPathComponent(".covane.json")
        let svg = Data(#"<svg xmlns="http://www.w3.org/2000/svg"/>"#.utf8)
        let other = folder.appendingPathComponent("other.svg")
        try svg.write(to: folder.appendingPathComponent("logo.svg"))
        let otherSVG = Data(#"<svg xmlns="http://www.w3.org/2000/svg" width="42"/>"#.utf8)
        try otherSVG.write(to: other)
        try Data(#"{"icon":"logo.svg"}"#.utf8).write(to: config)
        let file = try AppearanceArguments(["--config", config.path]).load()
        #expect(file.icon?.dataURL == (try ReportIcon(svg: svg)).dataURL)
        let overridden = try AppearanceArguments(["--config", config.path, "--icon", other.path])
            .load()
        #expect(overridden.icon?.dataURL == (try ReportIcon(svg: otherSVG)).dataURL)
    }

    @Test func missingIconFileFails() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        #expect(throws: (any Error).self) {
            try AppearanceArguments(["--icon", missing.path]).load()
        }
    }

    @Test func missingExplicitSettingsFileFails() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        let arguments = try AppearanceArguments(["--config", missing.path])
        #expect(throws: (any Error).self) { try arguments.load() }
    }
}
