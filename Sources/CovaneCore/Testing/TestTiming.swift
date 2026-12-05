import Foundation

/// Runner-measured elapsed intervals, independent of the case timers in JUnit XML.
public struct TestTiming: Sendable, Equatable, Encodable {
    public struct Group: Sendable, Equatable, Codable {
        public let label: String?
        public let elapsedSeconds: Double
    }

    public let elapsedSeconds: Double?
    public let groups: [Group]

    /// Records one command interval, optionally covering a named test group as well.
    /// Throws when the measured seconds are negative or nonfinite.
    public init(elapsedSeconds: Double, groupLabel: String? = nil) throws {
        guard elapsedSeconds.isFinite && elapsedSeconds >= 0 else {
            throw TestTimingError.invalidDuration
        }
        self.elapsedSeconds = elapsedSeconds
        groups = groupLabel.map { [Group(label: $0, elapsedSeconds: elapsedSeconds)] } ?? []
    }

    /// Reads timing JSON. Throws for malformed JSON, invalid durations or duplicate labels.
    public init(json: Data) throws {
        let decoded = try JSONDecoder().decode(Measurements.self, from: json)
        elapsedSeconds = decoded.elapsedSeconds
        groups = decoded.groups ?? []
        let durations = groups.map(\.elapsedSeconds) + [elapsedSeconds].compactMap { $0 }
        guard durations.allSatisfy({ $0.isFinite && $0 >= 0 }) else {
            throw TestTimingError.invalidDuration
        }
        var labels: Set<String?> = []
        for group in groups {
            guard labels.insert(group.label).inserted else {
                throw TestTimingError.duplicateGroup(group.label)
            }
        }
    }

    /// Rejects group measurements that do not describe one of the supplied test groups.
    public func validateGroups(in results: TestResults?) throws {
        let labels = Set(results?.groups.map(\.label) ?? [])
        for group in groups where !labels.contains(group.label) {
            throw TestTimingError.unknownGroup(group.label)
        }
    }

    public func elapsedSeconds(for label: String?) -> Double? {
        groups.first { $0.label == label }?.elapsedSeconds
    }

    private struct Measurements: Decodable {
        let elapsedSeconds: Double?
        let groups: [Group]?
    }
}

public enum TestTimingError: Error, Equatable, CustomStringConvertible {
    case invalidDuration
    case duplicateGroup(String?)
    case unknownGroup(String?)

    public var description: String {
        switch self {
        case .invalidDuration: "Test timing requires finite, nonnegative elapsed seconds."
        case .duplicateGroup(let label): "Duplicate test timing group \"\(label ?? "Tests")\"."
        case .unknownGroup(let label): "Test timing names an unknown group \"\(label ?? "Tests")\"."
        }
    }
}
