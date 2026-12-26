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

    @Test func mergingSingleTimingKeepsRunMeasurement() throws {
        let single = try TestTiming(elapsedSeconds: 4.2, groupLabel: "unit")
        let merged = try TestTiming(merging: [single])
        #expect(merged.elapsedSeconds == 4.2)
        #expect(merged.elapsedSeconds(for: "unit") == 4.2)
    }

    @Test func mergingMultipleTimingsCombinesGroupsAndOmitsRunMeasurement() throws {
        let unit = try TestTiming(elapsedSeconds: 4.0, groupLabel: "unit")
        let browser = try TestTiming(elapsedSeconds: 9.5, groupLabel: "browser")
        let merged = try TestTiming(merging: [unit, browser])
        #expect(merged.elapsedSeconds == nil)
        #expect(merged.groups.map(\.label) == ["unit", "browser"])
        #expect(merged.elapsedSeconds(for: "unit") == 4.0)
        #expect(merged.elapsedSeconds(for: "browser") == 9.5)
    }

    @Test func mergingEmptyTimingsHasNoMeasurements() throws {
        let merged = try TestTiming(merging: [])
        #expect(merged.elapsedSeconds == nil)
        #expect(merged.groups.isEmpty)
    }

    @Test func mergingRejectsDuplicateGroupLabels() throws {
        let first = try TestTiming(elapsedSeconds: 1.0, groupLabel: "unit")
        let second = try TestTiming(elapsedSeconds: 2.0, groupLabel: "unit")
        #expect(throws: TestTimingError.duplicateGroup("unit")) {
            try TestTiming(merging: [first, second])
        }
    }

    @Test func mergingMultipleTimingsWithMissingEntryOmitsRunMeasurement() throws {
        let unit = try TestTiming(elapsedSeconds: 4.0, groupLabel: "unit")
        let merged = try TestTiming(merging: [unit, nil])
        #expect(merged.elapsedSeconds == nil)
        #expect(merged.groups.map(\.label) == ["unit"])
        #expect(merged.elapsedSeconds(for: "unit") == 4.0)
    }

    @Test func mergingRejectsDuplicateDefaultGroups() throws {
        let first = try TestTiming(json: Data(#"{"groups":[{"elapsedSeconds":1}]}"#.utf8))
        let second = try TestTiming(
            json: Data(#"{"groups":[{"label":null,"elapsedSeconds":2}]}"#.utf8))
        #expect(throws: TestTimingError.duplicateGroup(nil)) {
            try TestTiming(merging: [first, second])
        }
    }
}
