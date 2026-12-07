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
        @Test func resolvePOSIXExecutableFindsBinaryAndSkipsNonExecutablesAndDirectories() throws {
            let tempRoot = FileManager.default.temporaryDirectory
                .appendingPathComponent("covane-resolve-\(UUID().uuidString)")
            let firstDir = tempRoot.appendingPathComponent("first")
            let secondDir = tempRoot.appendingPathComponent("second")
            let thirdDir = tempRoot.appendingPathComponent("third")
            try FileManager.default.createDirectory(at: firstDir, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(
                at: secondDir.appendingPathComponent("mytool"), withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: thirdDir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: tempRoot) }

            let nonExecutable = firstDir.appendingPathComponent("mytool")
            try Data("text".utf8).write(to: nonExecutable)

            let executable = thirdDir.appendingPathComponent("mytool")
            try Data("#!/bin/sh\n".utf8).write(to: executable)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o755], ofItemAtPath: executable.path)

            let resolved = resolvePOSIXExecutable(
                "mytool",
                pathEnvironment: "\(firstDir.path):\(secondDir.path):\(thirdDir.path)"
            )
            #expect(resolved?.standardizedFileURL == executable.standardizedFileURL)
            #expect(
                resolvePOSIXExecutable(
                    "missing-tool",
                    pathEnvironment: "\(firstDir.path):\(secondDir.path):\(thirdDir.path)"
                ) == nil)
        }
    #endif

    @Test func resolveWindowsExecutablePrefersPATHEXTOverExtensionlessAndHandlesDottedNames() throws
    {
        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("covane-resolve-win-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        let extensionless = tempRoot.appendingPathComponent("covane")
        try Data("#!/bin/sh\n".utf8).write(to: extensionless)

        let cmdFile = tempRoot.appendingPathComponent("covane.cmd")
        try Data("@echo off\r\n".utf8).write(to: cmdFile)

        let dottedExe = tempRoot.appendingPathComponent("python3.12.exe")
        try Data().write(to: dottedExe)

        #expect(
            resolveWindowsExecutable(
                "covane",
                pathEnvironment: tempRoot.path,
                pathExtensions: ".EXE;.CMD"
            )?.standardizedFileURL == cmdFile.standardizedFileURL)
        #expect(
            resolveWindowsExecutable(
                "covane.cmd",
                pathEnvironment: tempRoot.path,
                pathExtensions: ".EXE;.CMD"
            )?.standardizedFileURL == cmdFile.standardizedFileURL)
        #expect(
            resolveWindowsExecutable(
                "python3.12",
                pathEnvironment: tempRoot.path,
                pathExtensions: ".EXE;.CMD"
            )?.standardizedFileURL == dottedExe.standardizedFileURL)
        #expect(resolveWindowsExecutable(#"C:\Tools\covane.exe"#) != nil)
    }

    @Test func processInvocationWrapsBatchWrappersInCmdExeAndEscapesMetacharacters() {
        let cmdURL = URL(fileURLWithPath: #"C:\Program Files\Google\Cloud SDK\gcloud.CMD"#)
        let batURL = URL(fileURLWithPath: #"C:\Tools\az.bat"#)
        let exeURL = URL(fileURLWithPath: #"C:\Tools\aws.exe"#)

        #expect(isWindowsBatchFile(cmdURL))
        #expect(isWindowsBatchFile(batURL))
        #expect(!isWindowsBatchFile(exeURL))

        let cmdInvocation = processInvocation(
            for: cmdURL,
            arguments: ["storage", "ls", "gs://bucket/a&b", "path with spaces&more"],
            comspec: #"C:\Windows\System32\cmd.exe"#
        )
        #expect(
            cmdInvocation.executableURL == URL(fileURLWithPath: #"C:\Windows\System32\cmd.exe"#))
        #expect(
            cmdInvocation.arguments == [
                "/d", "/c", "call", cmdURL.path,
                "storage", "ls", "gs://bucket/a^&b", "path with spaces&more",
            ])

        let exeInvocation = processInvocation(
            for: exeURL,
            arguments: ["s3", "ls", "s3://bucket/a&b"],
            comspec: #"C:\Windows\System32\cmd.exe"#
        )
        #expect(exeInvocation.executableURL == exeURL)
        #expect(exeInvocation.arguments == ["s3", "ls", "s3://bucket/a&b"])
    }
}
