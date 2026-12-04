import CovaneCore
import Foundation

/// Runs a wrapped command, streams its stdout and stderr live while buffering them,
/// writes the single-case JUnit XML file, and exits with the command's own exit code.
func runRecord(options: RecordOptions) -> Never {
    let stdoutPipe = Pipe()
    let stderrPipe = Pipe()
    let stdoutBuffer = OutputBuffer()
    let stderrBuffer = OutputBuffer()
    let drainGroup = DispatchGroup()

    let process = Process()
    let executable = options.command[0]
    if executable.contains("/") {
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = Array(options.command.dropFirst())
    } else {
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = options.command
    }
    process.standardOutput = stdoutPipe
    process.standardError = stderrPipe

    drainGroup.enter()
    stdoutPipe.fileHandleForReading.readabilityHandler = { handle in
        let chunk = handle.availableData
        if chunk.isEmpty {
            handle.readabilityHandler = nil
            drainGroup.leave()
        } else {
            FileHandle.standardOutput.write(chunk)
            stdoutBuffer.append(chunk)
        }
    }

    drainGroup.enter()
    stderrPipe.fileHandleForReading.readabilityHandler = { handle in
        let chunk = handle.availableData
        if chunk.isEmpty {
            handle.readabilityHandler = nil
            drainGroup.leave()
        } else {
            FileHandle.standardError.write(chunk)
            stderrBuffer.append(chunk)
        }
    }

    let startNanoseconds = DispatchTime.now().uptimeNanoseconds
    do {
        try process.run()
    } catch {
        stdoutPipe.fileHandleForReading.readabilityHandler = nil
        stderrPipe.fileHandleForReading.readabilityHandler = nil
        let seconds = elapsedSeconds(since: startNanoseconds)
        let recorded = JUnitWriter.RecordedCase(
            suite: options.suite,
            name: options.name,
            classname: options.classname,
            seconds: seconds,
            exitStatus: 1,
            failureMessage: error.localizedDescription
        )
        try? writeJUnitXML(JUnitWriter.xml(for: recorded), to: options.outputPath)
        fail("covane record: \(error.localizedDescription)", status: 1)
    }

    process.waitUntilExit()
    drainGroup.wait()

    let seconds = elapsedSeconds(since: startNanoseconds)
    let exitStatus: Int32 =
        process.terminationReason == .uncaughtSignal
        ? 128 + process.terminationStatus
        : process.terminationStatus

    let recorded = JUnitWriter.RecordedCase(
        suite: options.suite,
        name: options.name,
        classname: options.classname,
        seconds: seconds,
        exitStatus: exitStatus,
        standardOutput: String(decoding: stdoutBuffer.data(), as: UTF8.self),
        standardError: String(decoding: stderrBuffer.data(), as: UTF8.self)
    )

    do {
        try writeJUnitXML(JUnitWriter.xml(for: recorded), to: options.outputPath)
    } catch {
        fail("covane record: \(error.localizedDescription)", status: 1)
    }

    exit(exitStatus)
}

private func elapsedSeconds(since startNanoseconds: UInt64) -> Double {
    let elapsed = DispatchTime.now().uptimeNanoseconds - startNanoseconds
    return Double(elapsed) / nanosecondsPerSecond
}

private let nanosecondsPerSecond = 1_000_000_000.0

private func writeJUnitXML(_ xml: String, to path: String) throws {
    let outputURL = URL(fileURLWithPath: path)
    try FileManager.default.createDirectory(
        at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(xml.utf8).write(to: outputURL)
}

private final class OutputBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var storage = Data()

    func append(_ chunk: Data) {
        lock.lock()
        storage.append(chunk)
        lock.unlock()
    }

    func data() -> Data {
        lock.lock()
        let copy = storage
        lock.unlock()
        return copy
    }
}
