import Foundation
import Testing

@testable import CovaneCLI

@Suite struct ProgramTests {
    @Test func runProgramReturnsStdoutAndStderrOnSuccess() throws {
        let result = try runProgram(
            shellCommand(
                posix: "printf 'out'; printf 'err' >&2",
                windows: "[Console]::Out.Write('out'); [Console]::Error.Write('err')"
            ),
            name: "sh"
        )
        #expect(String(decoding: result.output, as: UTF8.self) == "out")
        #expect(String(decoding: result.errors, as: UTF8.self) == "err")
    }

    @Test func runProgramThrowsWithStderrWhenCommandFails() {
        let error = #expect(throws: ProgramError.self) {
            try runProgram(
                shellCommand(
                    posix: "printf 'bad input\\n' >&2; exit 2",
                    windows: "[Console]::Error.Write(\"bad input`n\"); exit 2"
                ),
                name: "tool"
            )
        }
        #expect(error?.description == "tool failed: bad input")
    }

    @Test func runProgramThrowsExitStatusWhenStderrIsEmpty() {
        let error = #expect(throws: ProgramError.self) {
            try runProgram(
                shellCommand(posix: "exit 3", windows: "exit 3"),
                name: "tool"
            )
        }
        #expect(error?.description == "tool failed: it exited with status 3.")
    }

    #if !os(Windows)
        @Test func resolveExecutableFindsBinaryOnPATHAndSkipsNonExecutables() throws {
            let tempRoot = FileManager.default.temporaryDirectory
                .appendingPathComponent("covane-resolve-\(UUID().uuidString)")
            let firstDir = tempRoot.appendingPathComponent("first")
            let secondDir = tempRoot.appendingPathComponent("second")
            try FileManager.default.createDirectory(at: firstDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(
                at: secondDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: tempRoot) }

            let nonExecutable = firstDir.appendingPathComponent("mytool")
            try Data("text".utf8).write(to: nonExecutable)

            let executable = secondDir.appendingPathComponent("mytool")
            try Data("#!/bin/sh\n".utf8).write(to: executable)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: executable.path)

            let resolved = resolveExecutable(
                "mytool",
                pathEnvironment: "\(firstDir.path):\(secondDir.path)",
                pathExtensions: nil,
                isWindows: false
            )
            #expect(resolved?.standardizedFileURL == executable.standardizedFileURL)
            #expect(
                resolveExecutable(
                    "missing-tool",
                    pathEnvironment: "\(firstDir.path):\(secondDir.path)",
                    pathExtensions: nil,
                    isWindows: false
                ) == nil)
        }
    #endif

    @Test func resolveExecutableFindsWindowsPATHEXTAndPathSeparators() throws {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-resolve-win-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let cmdFile = tempRoot.appendingPathComponent("covane.cmd")
        try Data("@echo off\r\n".utf8).write(to: cmdFile)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: cmdFile.path)

        let resolved = resolveExecutable(
            "covane",
            pathEnvironment: tempRoot.path,
            pathExtensions: ".EXE;.CMD",
            isWindows: true
        )
        #expect(resolved?.standardizedFileURL == cmdFile.standardizedFileURL)
        #expect(resolveExecutable(#"C:\Tools\covane.exe"#, isWindows: true) != nil)
    }

}
