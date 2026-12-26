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
        #expect(html.contains(#"<p class="test-figure">2.00<span> s</span></p>"#))
        #expect(
            html.contains(
                elapsed == 1e308
                    ? #"<p class="test-figure">1e+308<span> s</span></p>"#
                    : #"<p class="test-figure">5.00<span> s</span></p>"#))
    }

    @Test func publishOptionsAcceptMultipleTimingFiles() throws {
        let options = try PublishOptions(arguments: [
            "--site", "site", "--pages-branch", "gh-pages",
            "--test-timing", "unit.json", "--test-timing", "browser.json",
        ])
        #expect(options.testTimingPaths == ["unit.json", "browser.json"])
    }

    @Test func reportMergesMultipleTimingFilesAndOmitsRunDuration() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-multi-timing-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("int main() {}\n".utf8).write(to: root.appendingPathComponent("main.c"))
        let export = """
            {"type":"llvm.coverage.json.export","version":"3.0.1","data":[{"files":[
            {"filename":"\(root.path)/main.c","segments":[[1,1,1,true,true,false]]}]}]}
            """
        try Data(export.utf8).write(to: root.appendingPathComponent("coverage.json"))
        try Data(#"<testsuite><testcase name="a" time="1"/></testsuite>"#.utf8)
            .write(to: root.appendingPathComponent("unit.xml"))
        try Data(#"<testsuite><testcase name="b" time="2"/></testsuite>"#.utf8)
            .write(to: root.appendingPathComponent("browser.xml"))
        try Data(#"{"elapsedSeconds":5,"groups":[{"label":"unit","elapsedSeconds":5}]}"#.utf8)
            .write(to: root.appendingPathComponent("unit.json"))
        try Data(#"{"elapsedSeconds":9,"groups":[{"label":"browser","elapsedSeconds":9}]}"#.utf8)
            .write(to: root.appendingPathComponent("browser.json"))
        let output = root.appendingPathComponent("site")
        _ = try runProgram(
            [
                try #require(findCovaneExecutable()).path,
                "--output", output.path,
                "--export", root.appendingPathComponent("coverage.json").path,
                "--sources", root.path,
                "--junit", "unit=\(root.path)/unit.xml",
                "--junit", "browser=\(root.path)/browser.xml",
                "--test-timing", root.appendingPathComponent("unit.json").path,
                "--test-timing", root.appendingPathComponent("browser.json").path,
            ], name: "covane")
        let totals = try RunTotals(
            json: Data(contentsOf: output.appendingPathComponent("totals.json")))
        #expect(totals.elapsedTestSeconds == nil)
        #expect(totals.testGroups?.map(\.label) == ["unit", "browser"])
        #expect(totals.testGroups?.map(\.elapsedSeconds) == [5, 9])
    }

    @Test func reportWithExportHonorsIncompleteCoverageStatus() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-export-status-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("int main() {}\n".utf8).write(to: root.appendingPathComponent("main.c"))
        let export = """
            {"type":"llvm.coverage.json.export","version":"3.0.1","data":[{"files":[
            {"filename":"\(root.path)/main.c","segments":[[1,1,1,true,true,false]]}]}]}
            """
        try Data(export.utf8).write(to: root.appendingPathComponent("coverage.json"))
        let output = root.appendingPathComponent("site")
        _ = try runProgram(
            [
                try #require(findCovaneExecutable()).path,
                "--output", output.path,
                "--export", root.appendingPathComponent("coverage.json").path,
                "--coverage-status", "incomplete",
                "--sources", root.path,
            ], name: "covane")
        let totals = try RunTotals(
            json: Data(contentsOf: output.appendingPathComponent("totals.json")))
        #expect(totals.incompleteCoverage == true)
    }

    @Test func unavailableAcceptsMultipleTimingFiles() throws {
        let options = try UnavailableOptions(arguments: [
            "--output", "site", "--reason", "Tests failed",
            "--test-timing", "unit.json", "--test-timing", "browser.json",
        ])
        #expect(options.testTimingPaths == ["unit.json", "browser.json"])
    }
}
