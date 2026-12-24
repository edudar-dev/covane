import CovaneCore
import Foundation

/// The JSON from `llvm-cov export` and whether it came from raw profiles recovered after
/// a failed test run (D2).
struct SwiftPMCoverageExport {
    let json: Data
    let incompleteCoverage: Bool
}

/// Makes the `llvm-cov export` of the SwiftPM package at `packagePath` (or the current
/// folder when nil) from what its last test run with coverage left (D2). Passes on
/// `llvm-cov`'s warnings.
func exportSwiftPMCoverage(
    packagePath: String? = nil, note: (String) -> Void
) throws -> SwiftPMCoverageExport {
    func swift(_ arguments: [String]) throws -> String {
        let name = "`swift \(arguments.joined(separator: " "))`"
        let output = try runProgram(["swift"] + arguments, name: name).output
        return String(decoding: output, as: UTF8.self)
    }
    let package = try SwiftPackage(
        describeJSON: Data(swift(SwiftPMCommand.describeArguments(packagePath: packagePath)).utf8))
    let build = try SwiftPMBuild(
        binPathOutput: swift(SwiftPMCommand.binPathArguments(packagePath: packagePath)),
        codecovPathOutput: swift(SwiftPMCommand.codecovPathArguments(packagePath: packagePath)))
    let (profilePath, incompleteCoverage, tempFolder) = try resolveProfile(for: build, note: note)
    defer {
        if let tempFolder { try? FileManager.default.removeItem(at: tempFolder) }
    }
    let export = try SwiftPMExport(
        package: package, build: build,
        binFolderEntries: FileManager.default.contentsOfDirectory(atPath: build.binFolder),
        profilePath: profilePath)
    if !export.ignoredBundles.isEmpty {
        let names = export.ignoredBundles.joined(separator: ", ")
        note("ignored test bundles that no declared test target builds: \(names)")
    }
    #if os(macOS)
        let llvmCov = try runProgram(
            ["xcrun"] + export.llvmCovArguments, name: "`xcrun llvm-cov export`")
    #else
        let llvmCov = try runProgram(
            export.llvmCovArguments, name: "`llvm-cov export`")
    #endif
    try FileHandle.standardError.write(contentsOf: llvmCov.errors)
    return SwiftPMCoverageExport(json: llvmCov.output, incompleteCoverage: incompleteCoverage)
}

/// Uses `default.profdata` when present; otherwise merges any `*.profraw` files into a
/// temporary folder so coverage from failed test runs is recovered without modifying
/// `.build` (D2).
private func resolveProfile(
    for build: SwiftPMBuild, note: (String) -> Void
) throws -> (profilePath: String, incompleteCoverage: Bool, tempFolder: URL?) {
    if FileManager.default.fileExists(atPath: build.profilePath) {
        return (build.profilePath, false, nil)
    }
    let entries = (try? FileManager.default.contentsOfDirectory(atPath: build.codecovFolder)) ?? []
    let rawProfiles = build.rawProfilePaths(in: entries)
    guard !rawProfiles.isEmpty else {
        throw SwiftPMExportError.noProfile(path: build.profilePath)
    }
    let tempFolder = FileManager.default.temporaryDirectory
        .appendingPathComponent("covane-profdata-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: tempFolder, withIntermediateDirectories: true)
    let mergedProfilePath = tempFolder.appendingPathComponent("default.profdata").path
    let mergeArguments = SwiftPMExport.llvmProfdataMergeArguments(
        rawProfiles: rawProfiles, outputPath: mergedProfilePath)
    do {
        #if os(macOS)
            let profdata = try runProgram(
                ["xcrun"] + mergeArguments, name: "`xcrun llvm-profdata merge`")
        #else
            let profdata = try runProgram(mergeArguments, name: "`llvm-profdata merge`")
        #endif
        try FileHandle.standardError.write(contentsOf: profdata.errors)
    } catch {
        try? FileManager.default.removeItem(at: tempFolder)
        throw error
    }
    let noun = rawProfiles.count == 1 ? "raw profile" : "raw profiles"
    note(
        "no default.profdata; recovered coverage from \(rawProfiles.count) \(noun) "
            + "(coverage may be incomplete)")
    return (mergedProfilePath, true, tempFolder)
}
