import Foundation
import Testing

@testable import CovaneCLI

@Suite struct GitTests {
    @Test func gitRunsCommandInGivenDirectoryAndReturnsOutput() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-git-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let git = Git(directory: tempRoot)
        try git.run(["init", "--quiet"])
        let topLevel = try git.run(["rev-parse", "--show-toplevel"])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedPath = URL(fileURLWithPath: topLevel).resolvingSymlinksInPath()
            .standardizedFileURL.path
        let expectedPath = tempRoot.resolvingSymlinksInPath().standardizedFileURL.path
        #if os(Windows)
            #expect(resolvedPath.lowercased() == expectedPath.lowercased())
        #else
            #expect(resolvedPath == expectedPath)
        #endif
    }

    @Test func gitThrowsGitErrorOnNonZeroExit() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-git-fail-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let git = Git(directory: tempRoot)
        let error = #expect(throws: GitError.self) {
            try git.run(["rev-parse", "--verify", "HEAD"])
        }
        #expect(error != nil)
        #expect(!error!.description.isEmpty)
    }

}
