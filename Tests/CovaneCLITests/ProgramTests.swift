import Foundation
import Testing

@testable import CovaneCLI

@Suite struct ProgramTests {
    @Test func runProgramReturnsStdoutAndStderrOnSuccess() throws {
        let result = try runProgram(
            ["/bin/sh", "-c", "printf 'out'; printf 'err' >&2"],
            name: "sh"
        )
        #expect(String(decoding: result.output, as: UTF8.self) == "out")
        #expect(String(decoding: result.errors, as: UTF8.self) == "err")
    }

    @Test func runProgramThrowsWithStderrWhenCommandFails() {
        let error = #expect(throws: ProgramError.self) {
            try runProgram(["/bin/sh", "-c", "printf 'bad input\\n' >&2; exit 2"], name: "tool")
        }
        #expect(error?.description == "tool failed: bad input")
    }

    @Test func runProgramThrowsExitStatusWhenStderrIsEmpty() {
        let error = #expect(throws: ProgramError.self) {
            try runProgram(["/bin/sh", "-c", "exit 3"], name: "tool")
        }
        #expect(error?.description == "tool failed: it exited with status 3.")
    }

}
