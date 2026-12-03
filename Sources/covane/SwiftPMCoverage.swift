import CovaneCore
import Foundation

/// Makes the `llvm-cov export` of the SwiftPM package in the current folder from what its
/// last test run with coverage left (D2). Passes on `llvm-cov`'s warnings.
func exportSwiftPMCoverage(note: (String) -> Void) throws -> Data {
    func swift(_ arguments: String...) throws -> String {
        let name = "`swift \(arguments.joined(separator: " "))`"
        let output = try runProgram(["swift"] + arguments, name: name).output
        return String(decoding: output, as: UTF8.self)
    }
    let package = try SwiftPackage(
        describeJSON: Data(swift("package", "describe", "--type", "json").utf8))
    let build = try SwiftPMBuild(
        binPathOutput: swift("build", "--enable-code-coverage", "--show-bin-path"),
        codecovPathOutput: swift("test", "--show-codecov-path"))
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
    let llvmCov = try runProgram(
        ["xcrun"] + export.xcrunArguments, name: "`xcrun llvm-cov export`")
    try FileHandle.standardError.write(contentsOf: llvmCov.errors)
    return llvmCov.output
}
