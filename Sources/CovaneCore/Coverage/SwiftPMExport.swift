import Foundation

/// A SwiftPM package, as far as exporting its coverage needs to know it.
public struct SwiftPackage: Sendable, Equatable {
    public let name: String
    public let testTargets: [String]

    /// - Throws: `SwiftPMExportError.unreadableDescription` unless given the output of
    ///   `swift package describe --type json`.
    public init(describeJSON: Data) throws {
        guard let described = try? JSONDecoder().decode(Description.self, from: describeJSON)
        else { throw SwiftPMExportError.unreadableDescription }
        name = described.name
        testTargets = described.targets.filter { $0.type == "test" }.map(\.name)
    }

    private struct Description: Decodable {
        struct Target: Decodable {
            let name: String
            let type: String
        }
        let name: String
        let targets: [Target]
    }
}

/// Where SwiftPM puts what a test run with coverage leaves.
public struct SwiftPMBuild: Sendable, Equatable {
    public let binFolder: String
    /// The folder holding `default.profdata` and any unmerged `*.profraw` files.
    public let codecovFolder: String
    public let profilePath: String

    /// Takes what `swift build --show-bin-path` and `swift test --show-codecov-path`
    /// print.
    public init(binPathOutput: String, codecovPathOutput: String) {
        binFolder = binPathOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        let codecovPath = codecovPathOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        let codecovURL = URL(fileURLWithPath: codecovPath).deletingLastPathComponent()
        codecovFolder = codecovURL.path
        profilePath = codecovURL.appendingPathComponent("default.profdata").path
    }

    /// The `*.profraw` files in `codecovFolder`, sorted by name for deterministic merges.
    public func rawProfilePaths(in entries: [String]) -> [String] {
        let codecovURL = URL(fileURLWithPath: codecovFolder)
        return entries.filter { $0.hasSuffix(".profraw") }.sorted().map {
            codecovURL.appendingPathComponent($0).path
        }
    }
}

/// How SwiftPM lays out test binaries in `binFolder` for a host OS.
public enum SwiftPMPlatform: Sendable, Equatable {
    /// macOS `.xctest` bundles (`<bundle>/Contents/MacOS/<name>`).
    case macOS
    /// Flat `.xctest` executables directly inside `binFolder` (Linux and Windows).
    case flatExecutable

    public static var current: Self {
        #if os(macOS)
            .macOS
        #else
            .flatExecutable
        #endif
    }
}

/// How to make the `llvm-cov export` of a package's test run (D2).
public struct SwiftPMExport: Sendable, Equatable {
    /// The arguments `llvm-cov` takes to write the export on standard output.
    public let llvmCovArguments: [String]
    /// Bundles in the bin folder that the package's test targets don't build, by name.
    public let ignoredBundles: [String]

    /// Takes the declared test targets' bundles, or under SwiftPM's native build system
    /// the one `<package>PackageTests.xctest` that holds them all.
    /// - Parameters:
    ///   - profilePath: an alternate merged profile path (for example, recovered into a
    ///     temporary folder from raw profiles); defaults to `build.profilePath`.
    /// - Throws: `SwiftPMExportError.noTestBundles` when neither is there, or
    ///   `missingTestBundles` when only some declared targets have a bundle.
    public init(
        package: SwiftPackage,
        build: SwiftPMBuild,
        binFolderEntries: [String],
        profilePath: String? = nil,
        platform: SwiftPMPlatform = .current
    ) throws {
        let found = Set(binFolderEntries.filter { $0.hasSuffix(Self.bundleSuffix) })
        let objectPaths: [String]
        switch platform {
        case .macOS:
            let selected = try Self.bundles(of: package, among: found, in: build.binFolder)
            objectPaths = selected.map { bundle in
                let executable = bundle.dropLast(Self.bundleSuffix.count)
                return "\(build.binFolder)/\(bundle)/Contents/MacOS/\(executable)"
            }
            ignoredBundles = found.subtracting(selected).sorted()
        case .flatExecutable:
            let selected: [String]?
            do {
                selected = try Self.bundles(of: package, among: found, in: build.binFolder)
            } catch SwiftPMExportError.noTestBundles {
                selected = nil
            }
            if let selected {
                objectPaths = selected.map { "\(build.binFolder)/\($0)" }
                ignoredBundles = found.subtracting(selected).sorted()
            } else if let libraries = try Self.swiftBuildTestLibraries(
                of: package, among: Set(binFolderEntries), in: build.binFolder)
            {
                objectPaths = libraries.map { "\(build.binFolder)/\($0)" }
                ignoredBundles = found.sorted()
            } else {
                throw SwiftPMExportError.noTestBundles(binFolder: build.binFolder)
            }
        }
        let objects = objectPaths.flatMap { ["-object", $0] }
        let resolvedProfilePath = profilePath ?? build.profilePath
        llvmCovArguments =
            ["llvm-cov", "export"] + objects
            + ["-instr-profile=\(resolvedProfilePath)", "-skip-functions"]
    }

    /// The arguments `llvm-profdata` takes to merge raw profiles into `outputPath`.
    public static func llvmProfdataMergeArguments(
        rawProfiles: [String], outputPath: String
    ) -> [String] {
        ["llvm-profdata", "merge", "-sparse"] + rawProfiles + ["-o", outputPath]
    }

    private static let bundleSuffix = ".xctest"

    private static func swiftBuildTestLibraries(
        of package: SwiftPackage, among entries: Set<String>, in binFolder: String
    ) throws -> [String]? {
        guard !package.testTargets.isEmpty else { return nil }
        for makeName: (String) -> String in [
            { "lib\($0).so" },
            { "\($0).so" },
            { "\($0).dll" },
            { "\($0)-test-runner" },
            { "\($0)-test-runner.exe" },
        ] {
            let missing = package.testTargets.filter { !entries.contains(makeName($0)) }
            if missing.count < package.testTargets.count {
                guard missing.isEmpty else {
                    throw SwiftPMExportError.missingTestBundles(
                        targets: missing.sorted(), binFolder: binFolder)
                }
                return package.testTargets.map(makeName).sorted()
            }
        }
        return nil
    }

    private static func bundles(
        of package: SwiftPackage, among found: Set<String>, in binFolder: String
    ) throws -> [String] {
        let nativeName = package.name + "PackageTests"
        // A test target may carry that name itself; its bundle then holds only its tests.
        if found.contains(nativeName + bundleSuffix) && !package.testTargets.contains(nativeName) {
            return [nativeName + bundleSuffix]
        }
        let missing = package.testTargets.filter { !found.contains($0 + bundleSuffix) }
        if missing.count == package.testTargets.count {
            throw SwiftPMExportError.noTestBundles(binFolder: binFolder)
        }
        guard missing.isEmpty else {
            throw SwiftPMExportError.missingTestBundles(
                targets: missing.sorted(), binFolder: binFolder)
        }
        return package.testTargets.map { $0 + bundleSuffix }.sorted()
    }
}

public enum SwiftPMExportError: Error, Equatable {
    case unreadableDescription
    case noProfile(path: String)
    case noTestBundles(binFolder: String)
    case missingTestBundles(targets: [String], binFolder: String)
}

/// Arguments for the `swift` commands that inspect a SwiftPM package's coverage build (D2).
public enum SwiftPMCommand {
    /// Arguments for `swift` to describe the package as JSON.
    public static func describeArguments(packagePath: String? = nil) -> [String] {
        ["package"] + packagePathArguments(packagePath) + ["describe", "--type", "json"]
    }

    /// Arguments for `swift` to print the coverage build's binary folder.
    public static func binPathArguments(packagePath: String? = nil) -> [String] {
        ["build"] + packagePathArguments(packagePath) + [
            "--enable-code-coverage", "--show-bin-path",
        ]
    }

    /// Arguments for `swift` to print the coverage JSON path beside `default.profdata`.
    public static func codecovPathArguments(packagePath: String? = nil) -> [String] {
        ["test"] + packagePathArguments(packagePath) + ["--show-codecov-path"]
    }

    private static func packagePathArguments(_ packagePath: String?) -> [String] {
        guard let packagePath else { return [] }
        return ["--package-path", packagePath]
    }
}

extension SwiftPMExportError: CustomStringConvertible {
    public var description: String {
        let remedy = "Run the tests with --enable-code-coverage."
        return switch self {
        case .unreadableDescription:
            "Cannot read the output of `swift package describe --type json`."
        case .noProfile(let path): "There is no coverage profile at \(path). \(remedy)"
        case .noTestBundles(let binFolder):
            "No test bundle of this package is in \(binFolder). \(remedy)"
        case .missingTestBundles(let targets, let binFolder):
            "No test bundle for \(targets.joined(separator: ", ")) is in \(binFolder). \(remedy)"
        }
    }
}
