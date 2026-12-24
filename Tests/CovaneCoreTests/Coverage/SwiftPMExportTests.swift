import CovaneCore
import Foundation
import Testing

private func described(_ name: String, testTargets: [String]) throws -> SwiftPackage {
    let targets = testTargets.map { #"{"name": "\#($0)", "type": "test"},"# }.joined()
    let json =
        #"{"name": "\#(name)", "targets": [\#(targets){"name": "A", "type": "library"}]}"#
    return try SwiftPackage(describeJSON: Data(json.utf8))
}

private let myKit = try! described("my-kit", testTargets: ["my-kit-tests", "OtherTests"])
private let build = SwiftPMBuild(
    binPathOutput: "/p/bin\n", codecovPathOutput: "/p/bin/codecov/my-kit.json\n")

extension Coverage {
    @Suite struct SwiftPMExportTests {
        private let targetBundles = ["OtherTests.xctest", "my-kit-tests.xctest"]

        private func export(
            _ entries: [String], of package: SwiftPackage = myKit,
            platform: SwiftPMPlatform = .macOS
        ) throws -> SwiftPMExport {
            try SwiftPMExport(
                package: package, build: build, binFolderEntries: entries, platform: platform)
        }

        @Test func readsThePackageNameAndTestTargetsFromItsDescription() {
            #expect(myKit.name == "my-kit")
            #expect(myKit.testTargets == ["my-kit-tests", "OtherTests"])
        }

        @Test func rejectsOutputThatIsNotAPackageDescription() {
            #expect(throws: SwiftPMExportError.unreadableDescription) {
                try SwiftPackage(describeJSON: Data("warning: no".utf8))
            }
        }

        @Test func theProfileIsBesideTheCodecovPath() {
            #expect(build.binFolder == "/p/bin")
            #expect(build.codecovFolder == "/p/bin/codecov")
            #expect(build.profilePath == "/p/bin/codecov/default.profdata")
        }

        @Test func rawProfilePathsSelectsAndSortsProfrawFiles() {
            let paths = build.rawProfilePaths(
                in: ["b.profraw", "default.profdata", "a.profraw", "notes.txt"])

            #expect(paths == ["/p/bin/codecov/a.profraw", "/p/bin/codecov/b.profraw"])
        }

        @Test func exportUsesCustomProfilePathWhenProvided() throws {
            let made = try SwiftPMExport(
                package: myKit, build: build, binFolderEntries: targetBundles,
                profilePath: "/tmp/recovered/default.profdata", platform: .macOS)

            #expect(
                made.llvmCovArguments.contains("-instr-profile=/tmp/recovered/default.profdata"))
        }

        @Test func llvmProfdataMergeArgumentsBuildsSparseMergeCommand() {
            let args = SwiftPMExport.llvmProfdataMergeArguments(
                rawProfiles: ["/p/bin/codecov/a.profraw", "/p/bin/codecov/b.profraw"],
                outputPath: "/tmp/recovered/default.profdata")

            #expect(
                args == [
                    "llvm-profdata", "merge", "-sparse",
                    "/p/bin/codecov/a.profraw", "/p/bin/codecov/b.profraw",
                    "-o", "/tmp/recovered/default.profdata",
                ])
        }

        @Test func exportsEveryDeclaredTestTargetsBundle() throws {
            let arguments = try export(targetBundles + ["codecov", "MyKit.o"]).llvmCovArguments

            #expect(
                arguments == [
                    "llvm-cov", "export",
                    "-object", "/p/bin/OtherTests.xctest/Contents/MacOS/OtherTests",
                    "-object", "/p/bin/my-kit-tests.xctest/Contents/MacOS/my-kit-tests",
                    "-instr-profile=/p/bin/codecov/default.profdata", "-skip-functions",
                ])
        }

        @Test func ignoresBundlesNoDeclaredTestTargetBuilds() throws {
            let made = try export(targetBundles + ["RenamedTests.xctest", "GoneTests.xctest"])

            #expect(made.ignoredBundles == ["GoneTests.xctest", "RenamedTests.xctest"])
            #expect(made.llvmCovArguments == (try export(targetBundles)).llvmCovArguments)
        }

        @Test func exportsTheOneBundleOfTheNativeBuildSystem() throws {
            let made = try export(["my-kitPackageTests.xctest", "OldPackageTests.xctest"])

            #expect(
                made.llvmCovArguments.contains(
                    "/p/bin/my-kitPackageTests.xctest/Contents/MacOS/my-kitPackageTests"))
            #expect(made.ignoredBundles == ["OldPackageTests.xctest"])
        }

        @Test func aTestTargetNamedLikeTheNativeBundleDoesNotStandForTheOthers() throws {
            let lookalike = try described("Kit", testTargets: ["KitPackageTests", "OtherTests"])

            #expect(throws: SwiftPMExportError.self) {  // OtherTests has no bundle.
                try export(["KitPackageTests.xctest"], of: lookalike)
            }
        }

        @Test func aDeclaredTestTargetWithoutABundleIsAnError() {
            #expect(
                throws: SwiftPMExportError.missingTestBundles(
                    targets: ["my-kit-tests"], binFolder: "/p/bin")
            ) {
                try export(["OtherTests.xctest"])
            }
        }

        @Test(arguments: [["my-kit-tests", "OtherTests"], []])
        func aBinFolderWithNoUsableBundleIsAnError(testTargets: [String]) throws {
            let package = try described("my-kit", testTargets: testTargets)

            #expect(throws: SwiftPMExportError.noTestBundles(binFolder: "/p/bin")) {
                try export(["Gone.xctest"], of: package)
            }
        }

        @Test(arguments: [
            SwiftPMExportError.noProfile(path: "/p/default.profdata"),
            .noTestBundles(binFolder: "/p/bin"),
            .missingTestBundles(targets: ["ATests"], binFolder: "/p/bin"),
        ])
        func aRunThatLeftNothingToExportSaysHowToRunTheTests(error: SwiftPMExportError) {
            #expect(error.description.hasSuffix("Run the tests with --enable-code-coverage."))
        }

        @Test func exportsFlatTestExecutableDirectlyOnLinuxAndWindows() throws {
            let made = try export(
                ["my-kitPackageTests.xctest", "OldPackageTests.xctest"],
                platform: .flatExecutable)

            #expect(
                made.llvmCovArguments == [
                    "llvm-cov", "export",
                    "-object", "/p/bin/my-kitPackageTests.xctest",
                    "-instr-profile=/p/bin/codecov/default.profdata", "-skip-functions",
                ])
            #expect(made.ignoredBundles == ["OldPackageTests.xctest"])
        }

        @Test func exportsSwiftBuildSharedLibrariesOnLinuxAndWindows() throws {
            let linux = try export(
                ["libOtherTests.so", "libmy-kit-tests.so", "my-kit-tests-test-runner"],
                platform: .flatExecutable)
            #expect(
                linux.llvmCovArguments == [
                    "llvm-cov", "export",
                    "-object", "/p/bin/libOtherTests.so",
                    "-object", "/p/bin/libmy-kit-tests.so",
                    "-instr-profile=/p/bin/codecov/default.profdata", "-skip-functions",
                ])

            let unprefixedLinux = try export(
                ["OtherTests.so", "my-kit-tests.so", "OtherTests-test-runner"],
                platform: .flatExecutable)
            #expect(
                unprefixedLinux.llvmCovArguments == [
                    "llvm-cov", "export",
                    "-object", "/p/bin/OtherTests.so",
                    "-object", "/p/bin/my-kit-tests.so",
                    "-instr-profile=/p/bin/codecov/default.profdata", "-skip-functions",
                ])

            let windows = try export(
                ["OtherTests.dll", "my-kit-tests.dll", "OtherTests-test-runner.exe"],
                platform: .flatExecutable)
            #expect(
                windows.llvmCovArguments == [
                    "llvm-cov", "export",
                    "-object", "/p/bin/OtherTests.dll",
                    "-object", "/p/bin/my-kit-tests.dll",
                    "-instr-profile=/p/bin/codecov/default.profdata", "-skip-functions",
                ])
        }

        @Test func flatExecutableFallsBackFromStaleBundleAndSupportsTestRunners() throws {
            let withStaleBundle = try export(
                ["OldPackageTests.xctest", "libOtherTests.so", "libmy-kit-tests.so"],
                platform: .flatExecutable)
            #expect(
                withStaleBundle.llvmCovArguments == [
                    "llvm-cov", "export",
                    "-object", "/p/bin/libOtherTests.so",
                    "-object", "/p/bin/libmy-kit-tests.so",
                    "-instr-profile=/p/bin/codecov/default.profdata", "-skip-functions",
                ])
            #expect(withStaleBundle.ignoredBundles == ["OldPackageTests.xctest"])

            let posixRunners = try export(
                ["OtherTests-test-runner", "my-kit-tests-test-runner"],
                platform: .flatExecutable)
            #expect(
                posixRunners.llvmCovArguments == [
                    "llvm-cov", "export",
                    "-object", "/p/bin/OtherTests-test-runner",
                    "-object", "/p/bin/my-kit-tests-test-runner",
                    "-instr-profile=/p/bin/codecov/default.profdata", "-skip-functions",
                ])

            let windowsRunners = try export(
                ["OtherTests-test-runner.exe", "my-kit-tests-test-runner.exe"],
                platform: .flatExecutable)
            #expect(
                windowsRunners.llvmCovArguments == [
                    "llvm-cov", "export",
                    "-object", "/p/bin/OtherTests-test-runner.exe",
                    "-object", "/p/bin/my-kit-tests-test-runner.exe",
                    "-instr-profile=/p/bin/codecov/default.profdata", "-skip-functions",
                ])
        }

        @Test func flatExecutableRejectsEmptyBinFolderAndIncompleteSwiftBuildLibraries() {
            #expect(throws: SwiftPMExportError.noTestBundles(binFolder: "/p/bin")) {
                try export([], platform: .flatExecutable)
            }
            #expect(
                throws: SwiftPMExportError.missingTestBundles(
                    targets: ["my-kit-tests"], binFolder: "/p/bin")
            ) {
                try export(["libOtherTests.so"], platform: .flatExecutable)
            }
        }

        @Test func swiftPMCommandsWithoutPackagePathOmitPackagePathFlag() {
            #expect(
                SwiftPMCommand.describeArguments() == ["package", "describe", "--type", "json"])
            #expect(
                SwiftPMCommand.binPathArguments()
                    == ["build", "--enable-code-coverage", "--show-bin-path"])
            #expect(SwiftPMCommand.codecovPathArguments() == ["test", "--show-codecov-path"])
        }

        @Test func swiftPMCommandsWithPackagePathPassPackagePathFlag() {
            #expect(
                SwiftPMCommand.describeArguments(packagePath: "TwinPanesKit")
                    == ["package", "--package-path", "TwinPanesKit", "describe", "--type", "json"])
            #expect(
                SwiftPMCommand.binPathArguments(packagePath: "TwinPanesKit")
                    == [
                        "build", "--package-path", "TwinPanesKit", "--enable-code-coverage",
                        "--show-bin-path",
                    ])
            #expect(
                SwiftPMCommand.codecovPathArguments(packagePath: "TwinPanesKit")
                    == ["test", "--package-path", "TwinPanesKit", "--show-codecov-path"])
        }

    }
}
