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

    @Test func missingExplicitSettingsFileFails() throws {
        let missing = FileManager.default.temporaryDirectory.appendingPathComponent(
            UUID().uuidString)
        let arguments = try AppearanceArguments(["--config", missing.path])
        #expect(throws: (any Error).self) { try arguments.load() }
    }
}
