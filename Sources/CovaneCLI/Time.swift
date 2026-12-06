import CovaneCore
import Dispatch
import Foundation

/// Streams the child's inherited I/O, records its elapsed interval and returns its exit status.
/// A launch or write failure throws. A failed launch leaves an empty timing object.
func runTime(options: TimeOptions) throws -> Int32 {
    let output = URL(fileURLWithPath: options.outputPath)
    try FileManager.default.createDirectory(
        at: output.deletingLastPathComponent(), withIntermediateDirectories: true)
    // Clear stale measurements and check the destination before starting the command.
    try Data("{}".utf8).write(to: output, options: .atomic)

    let process = Process()
    configureProcess(process, command: options.command)

    let started = DispatchTime.now().uptimeNanoseconds
    try process.run()
    process.waitUntilExit()
    let nanoseconds = DispatchTime.now().uptimeNanoseconds - started
    let timing = try TestTiming(
        elapsedSeconds: Double(nanoseconds) / nanosecondsPerSecond,
        groupLabel: options.groupLabel)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(timing).write(to: output, options: .atomic)
    return process.terminationReason == .uncaughtSignal
        ? 128 + process.terminationStatus : process.terminationStatus
}

private let nanosecondsPerSecond = 1_000_000_000.0
