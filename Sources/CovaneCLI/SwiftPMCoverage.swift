import CovaneCore
import Foundation

/// Makes the `llvm-cov export` of the SwiftPM package at `packagePath` (or the current
/// folder when nil) from what its last test run with coverage left (D2). Passes on
/// `llvm-cov`'s warnings.
func exportSwiftPMCoverage(packagePath: String? = nil, note: (String) -> Void) throws -> Data {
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
    guard FileManager.default.fileExists(atPath: build.profilePath) else {
        throw SwiftPMExportError.noProfile(path: build.profilePath)
    }
    let export = try SwiftPMExport(
        package: package, build: build,
        binFolderEntries: FileManager.default.contentsOfDirectory(atPath: build.binFolder))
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
    return llvmCov.output
}
