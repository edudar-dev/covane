import CovaneCore
import Foundation
import Testing

@Suite struct TestTimingTests {
    @Test func recordingWithoutAGroupWritesOnlyTheRunMeasurement() throws {
        let timing = try TestTiming(elapsedSeconds: 2.5)
        let read = try TestTiming(json: JSONEncoder().encode(timing))
        #expect(read.elapsedSeconds == 2.5)
        #expect(read.groups.isEmpty)
    }

    @Test func readsRunAndDefaultGroupMeasurements() throws {
        let timing = try TestTiming(
            json: Data(#"{"elapsedSeconds":42.7,"groups":[{"elapsedSeconds":0}]}"#.utf8))
        #expect(timing.elapsedSeconds == 42.7)
        #expect(timing.elapsedSeconds(for: nil) == 0)
        #expect(timing.elapsedSeconds(for: "unit") == nil)
    }

    @Test(arguments: [
        #"{"elapsedSeconds":-1}"#,
        #"{"elapsedSeconds":1e999}"#,
        #"{"groups":[{"label":"unit","elapsedSeconds":-1}]}"#,
        #"{"groups":[{"elapsedSeconds":1},{"label":null,"elapsedSeconds":2}]}"#,
        #"{"groups":[{"label":"unit","elapsedSeconds":1},{"label":"unit","elapsedSeconds":2}]}"#,
    ])
    func rejectsInvalidMeasurements(json: String) {
        #expect(throws: (any Error).self) {
            try TestTiming(json: Data(json.utf8))
        }
    }

    @Test func rejectsUnknownGroups() throws {
        let timing = try TestTiming(
            json: Data(#"{"groups":[{"label":"unit","elapsedSeconds":1}]}"#.utf8))
        #expect(throws: TestTimingError.unknownGroup("unit")) {
            try timing.validateGroups(in: TestResults(cases: []))
        }
    }

    @Test func emptyTimingHasNoMeasurements() throws {
        let timing = try TestTiming(json: Data("{}".utf8))
        #expect(timing.elapsedSeconds == nil)
        #expect(timing.groups.isEmpty)
    }
}
