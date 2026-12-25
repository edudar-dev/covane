import CovaneCore
import Foundation

let root = CommandLine.arguments[1]
let exportPath = CommandLine.arguments[2]
let output = URL(fileURLWithPath: CommandLine.arguments[3])
guard let origin = ISO8601DateFormatter().date(from: "2026-12-01T08:00:00Z") else {
    throw CocoaError(.formatting)
}
let day: TimeInterval = 86_400
/// Runs land anywhere in this long after the origin's time of day.
let workingDay = 14 * 60 * 60
let title = "Covane samples"

/// Made-up variety that comes out the same on every run, so regenerating the samples
/// changes them only when their inputs do. This is SplitMix64.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: String) {
        state = seed.unicodeScalars.reduce(0) { $0 &* 31 &+ UInt64($1.value) }
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        return mixed ^ (mixed >> 31)
    }
}

/// A time on the given day after the origin, different for each commit.
func runDate(onDay index: Int, commit: String) -> Date {
    var generator = SeededGenerator(seed: "date " + commit)
    let secondsIntoDay = Int.random(in: 0..<workingDay, using: &generator)
    return origin.addingTimeInterval(day * Double(index) + Double(secondsIntoDay))
}

func write(_ files: [CoverageSite.File], in folder: String) throws {
    for file in files {
        let path = output.appendingPathComponent(folder).appendingPathComponent(file.path)
        try FileManager.default.createDirectory(
            at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        try file.contents.write(to: path, atomically: true, encoding: .utf8)
    }
}

struct SampleTestGroup {
    let label: String
    let caseCount: Int
    /// How long one of its cases takes.
    let milliseconds: ClosedRange<Int>
}

let testGroups = [
    SampleTestGroup(label: "unit", caseCount: 12, milliseconds: 1...120),
    SampleTestGroup(label: "smoke", caseCount: 3, milliseconds: 200...1_800),
    SampleTestGroup(label: "e2e", caseCount: 2, milliseconds: 2_000...14_000),
]

func tests(commit: String, failing: Bool) throws -> TestResults {
    var generator = SeededGenerator(seed: "tests " + commit)
    return try TestResults(
        merging: testGroups.map { group in
            let label = group.label
            let cases = (1...group.caseCount).map { number in
                let milliseconds = Int.random(in: group.milliseconds, using: &generator)
                let seconds = String(format: "%.3f", Double(milliseconds) / 1_000)
                let failure =
                    failing && label == "e2e" && number == 2
                    ? "<failure message=\"Expected report link\">Expected Coverage link after publish.\nFound: empty page.</failure>"
                    : ""
                return
                    "<testcase classname=\"\(label.capitalized)Checks\" name=\"\(label)Scenario\(number)\" time=\"\(seconds)\">\(failure)</testcase>"
            }.joined()
            return try TestResults(
                junitXML: Data("<testsuite>\(cases)</testsuite>".utf8), label: label)
        })
}

func record(_ files: [CoverageSite.File], folder: String) throws -> HistoryRun {
    guard let json = files.first(where: { $0.path == RunTotals.fileName }) else {
        throw CocoaError(.fileReadCorruptFile)
    }
    return HistoryRun(folder: folder, totals: try RunTotals(json: Data(json.contents.utf8)))
}

func coverage(
    _ export: CoverageExport, family: String, commit: String, subject: String,
    date: Date, previous: [HistoryRun], failing: Bool = false
) throws -> HistoryRun {
    let site = try CoverageSite(
        export: export, sourcesRoot: family == "swift" ? root + "/Sources" : "/sample/Sources",
        title: title, tests: .results(tests(commit: commit, failing: failing)), commit: commit,
        subject: subject,
        date: date, baseline: previous.last(where: { $0.totals.unavailable == nil })?.totals,
        historyPath: "../index.html", publishedRuns: previous.map(\.totals)
    ) { path in
        if family == "native" {
            return path.hasSuffix("/demo.c") ? nativeSource : stepsSource
        }
        return try String(contentsOfFile: path, encoding: .utf8)
    }
    try write(site.files, in: "\(family)/tests/\(commit)")
    return try record(site.files, folder: commit)
}

func unavailable(
    _ reason: String, family: String, commit: String, date: Date,
    previous: [HistoryRun], failing: Bool = false
) throws -> HistoryRun {
    let site = try UnavailableSite(
        title: title, reason: reason, commit: commit, subject: reason, date: date,
        links: UnavailableLinks(
            runURL: "https://example.com/actions/runs/42", publishedRuns: previous),
        results: failing ? tests(commit: commit, failing: true) : nil)
    try write(site.files, in: "\(family)/tests/\(commit)")
    return try record(site.files, folder: commit)
}

func history(_ runs: [HistoryRun], family: String) throws {
    let page = try HistoryPage(title: title, runs: runs)
    let folder = output.appendingPathComponent("\(family)/tests")
    try page.html.write(
        to: folder.appendingPathComponent("index.html"),
        atomically: true, encoding: .utf8)
    try SiteStylesheet.contents.write(
        to: folder.appendingPathComponent(SiteStylesheet.fileName),
        atomically: true, encoding: .utf8)
}

let nativeSource = """
    int classify(int value, int ready) {
        int result = 0;

        if (value > 0 && ready) {
            result = 1;
        }
        if (value < 0 && ready) {
            result = -1;
        }

        if (result == 0) {
            return 0;
        }

        return result;

    }

    """
/// Lines in each file that exists to show the yellow and red coverage tiers.
let stepCount = 20
let stepsSource = (1...stepCount).map { "int step_\($0)(void) { return \($0); }" }
    .joined(separator: "\n")

/// How many of their first lines the two partly tested native files ran.
struct PartialCoverage {
    let parserLines: Int
    let socketLines: Int
}

/// llvm-cov's per-file region totals, which Covane reads rather than the segments.
func regionSummary(count: Int, covered: Int) -> String {
    "{\"regions\":{\"count\":\(count),\"covered\":\(covered)}}"
}

/// An export record for a file that ran its first `coveredLines` lines and no others.
func stepsRecord(_ name: String, coveredLines: Int) -> String {
    """
    {"filename":"/sample/Sources/Native/\(name)",
    "summary":\(regionSummary(count: stepCount, covered: coveredLines)),
    "segments":[[1,1,1,true,true,false],
    [\(coveredLines),2,0,true,true,false],[\(stepCount),80,0,false,false,false]]}
    """
}

/// The regions of `demo.c`: the function, and the block one variant never runs.
let demoRegionCount = 2

/// One variant of the native fixture: whether a block never ran, and how much of the
/// partly tested files did. It has no branch or condition records, since the coverage
/// Covane reports in practice doesn't include them yet.
func nativeExport(missesBlock: Bool, partial: PartialCoverage) throws -> CoverageExport {
    let segments =
        missesBlock
        ? "[[1,1,2,true,true,false],[10,1,0,true,true,false],[17,1,0,false,false,false]]"
        : "[[1,1,2,true,true,false],[17,1,0,false,false,false]]"
    let demoRegions = regionSummary(
        count: demoRegionCount, covered: missesBlock ? demoRegionCount - 1 : demoRegionCount)
    let json = """
        {"type":"llvm.coverage.json.export","version":"3.0.1","data":[{"files":[{
        "filename":"/sample/Sources/Native/demo.c","summary":\(demoRegions),
        "segments":\(segments)},
        \(stepsRecord("parser.c", coveredLines: partial.parserLines)),
        \(stepsRecord("socket.c", coveredLines: partial.socketLines))]}]}
        """
    return try CoverageExport(json: Data(json.utf8))
}

let realJSON = try Data(contentsOf: URL(fileURLWithPath: exportPath))
let realExport = try CoverageExport(json: realJSON)
guard var subset = try JSONSerialization.jsonObject(with: realJSON) as? [String: Any],
    var records = subset["data"] as? [[String: Any]],
    let exportedFiles = records.first?["files"] as? [[String: Any]]
else { throw CocoaError(.fileReadCorruptFile) }
/// A made-up earlier state of the package: only its first files.
func snapshot(fileCount: Int) throws -> CoverageExport {
    records[0]["files"] = Array(exportedFiles.prefix(fileCount))
    subset["data"] = records
    return try CoverageExport(json: JSONSerialization.data(withJSONObject: subset))
}
var swiftRuns: [HistoryRun] = []
swiftRuns.append(
    try coverage(
        snapshot(fileCount: 3), family: "swift", commit: "a100001",
        subject: "First sample snapshot", date: runDate(onDay: 0, commit: "a100001"),
        previous: []))
swiftRuns.append(
    try unavailable(
        "Tests did not run", family: "swift", commit: "a100002",
        date: runDate(onDay: 1, commit: "a100002"), previous: swiftRuns))
let laterSnapshots = [
    (commit: "a100004", fileCount: 6, subject: "Read branch data"),
    (commit: "a100005", fileCount: 10, subject: "Add report totals"),
    (commit: "a100006", fileCount: 15, subject: "Add the history page"),
    (commit: "a100007", fileCount: 21, subject: "Publish runs to a branch"),
]
for (offset, later) in laterSnapshots.enumerated() {
    swiftRuns.append(
        try coverage(
            snapshot(fileCount: later.fileCount), family: "swift", commit: later.commit,
            subject: later.subject, date: runDate(onDay: offset + 2, commit: later.commit),
            previous: swiftRuns))
}
swiftRuns.append(
    try coverage(
        realExport, family: "swift", commit: "a100003",
        subject: "Current package coverage",
        date: runDate(onDay: laterSnapshots.count + 2, commit: "a100003"),
        previous: swiftRuns))
try history(swiftRuns, family: "swift")
var nativeRuns: [HistoryRun] = []
nativeRuns.append(
    try coverage(
        nativeExport(missesBlock: true, partial: PartialCoverage(parserLines: 11, socketLines: 4)),
        family: "native", commit: "b100001",
        subject: "Earlier native sample", date: runDate(onDay: 0, commit: "b100001"), previous: []))
nativeRuns.append(
    try coverage(
        nativeExport(
            missesBlock: false, partial: PartialCoverage(parserLines: 17, socketLines: 12)),
        family: "native", commit: "b100002",
        subject: "Cover every demo line", date: runDate(onDay: 1, commit: "b100002"),
        previous: nativeRuns,
        failing: true))
for (offset, reason) in ["Tests failed", "Tests did not run", "Report could not be built"]
    .enumerated()
{
    nativeRuns.append(
        try unavailable(
            reason, family: "native", commit: "b10000\(offset + 3)",
            date: runDate(onDay: offset + 2, commit: "b10000\(offset + 3)"), previous: nativeRuns,
            failing: offset == 0))
}
nativeRuns.append(
    try coverage(
        nativeExport(missesBlock: true, partial: PartialCoverage(parserLines: 15, socketLines: 8)),
        family: "native", commit: "b100006", subject: "Rework the parser",
        date: runDate(onDay: 5, commit: "b100006"), previous: nativeRuns))
nativeRuns.append(
    try coverage(
        nativeExport(
            missesBlock: false, partial: PartialCoverage(parserLines: 17, socketLines: 11)),
        family: "native", commit: "b100007", subject: "Restore parser tests",
        date: runDate(onDay: 6, commit: "b100007"), previous: nativeRuns))
try history(nativeRuns, family: "native")
let first = try unavailable(
    "Report could not be built", family: "first-run", commit: "c100001",
    date: runDate(onDay: 0, commit: "c100001"), previous: [])
try history([first], family: "first-run")
print("Generated real package, native and no-data reports in \(output.lastPathComponent)")
