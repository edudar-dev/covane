import CovaneCore
import Foundation
import Testing

@testable import CovaneCLI

@Suite struct TestTimingCLITests {
    @Test(arguments: [
        ("report", Double?(5)), ("unavailable", 5), ("report", 1e308),
        ("report", nil), ("unavailable", nil),
    ])
    func commandUsesAvailableTiming(command: String, elapsed: Double?) throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-timing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("int main() {}\n".utf8).write(to: root.appendingPathComponent("main.c"))
        let export = """
            {"type":"llvm.coverage.json.export","version":"3.0.1","data":[{"files":[
            {"filename":"\(root.path)/main.c","segments":[[1,1,1,true,true,false]]}]}]}
            """
        try Data(export.utf8).write(to: root.appendingPathComponent("coverage.json"))
        try Data(#"<testsuite><testcase name="a" time="8000"/></testsuite>"#.utf8)
            .write(to: root.appendingPathComponent("tests.xml"))
        if let elapsed {
            let timingJSON = """
                {"elapsedSeconds":\(elapsed),"groups":[{"label":"unit","elapsedSeconds":2}]}
                """
            try Data(timingJSON.utf8).write(to: root.appendingPathComponent("timing.json"))
        }
        let output = root.appendingPathComponent("site")
        var arguments = [
            "--output", output.path, "--junit", "unit=\(root.path)/tests.xml",
            "--test-timing", root.appendingPathComponent("timing.json").path,
        ]
        if command == "unavailable" {
            arguments = ["unavailable", "--reason", "Tests failed"] + arguments
        } else {
            arguments += [
                "--export", root.appendingPathComponent("coverage.json").path,
                "--sources", root.path,
            ]
        }
        _ = try runProgram(
            [try #require(findCovaneExecutable()).path] + arguments, name: "covane")
        let totals = try RunTotals(
            json: Data(contentsOf: output.appendingPathComponent("totals.json")))
        if elapsed == nil {
            #expect(totals.elapsedTestSeconds == nil)
            #expect(totals.testGroups?.first?.elapsedSeconds == nil)
            let html = try String(
                contentsOf: output.appendingPathComponent("tests.html"), encoding: .utf8)
            #expect(!html.contains(#"class="duration""#))
            return
        }
        #expect(totals.elapsedTestSeconds == elapsed)
        #expect(totals.testGroups?.first?.elapsedSeconds == 2)
        #expect(totals.testGroups?.first?.seconds == nil)
        let html = try String(
            contentsOf: output.appendingPathComponent("tests.html"), encoding: .utf8)
        #expect(html.contains(#"Elapsed test time <strong class="test-figure">2.00 s</strong>"#))
        #expect(
            html.contains(
                elapsed == 1e308
                    ? #"Elapsed test time <strong class="test-figure">1e+308 s</strong>"#
                    : #"Elapsed test time <strong class="test-figure">5.00 s</strong>"#))
    }

    @Test func publishOptionsAcceptTimingFile() throws {
        let options = try PublishOptions(arguments: [
            "--site", "site", "--pages-branch", "gh-pages", "--test-timing", "timing.json",
        ])
        #expect(options.testTimingPath == "timing.json")
    }
}
