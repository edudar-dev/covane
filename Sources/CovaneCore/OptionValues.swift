import Foundation

/// The `--option value` pairs, preserving repeated values in argument order.
struct OptionValues {
    private var values: [String: [String]] = [:]

    /// - Throws: `ReportOptionsError` for an option outside `allowed` or without its value.
    init(arguments: [String], allowed: Set<String>) throws {
        var index = arguments.startIndex
        while index < arguments.endIndex {
            let option = arguments[index]
            guard allowed.contains(option) else {
                throw ReportOptionsError.unknownOption(option)
            }
            guard index + 1 < arguments.endIndex else {
                throw ReportOptionsError.missingValue(option: option)
            }
            values[option, default: []].append(arguments[index + 1])
            index += 2
        }
    }

    subscript(option: String) -> String? { values[option]?.last }

    func all(_ option: String) -> [String] { values[option] ?? [] }

    func required(_ option: String) throws -> String {
        guard let value = self[option] else { throw ReportOptionsError.missingOption(option) }
        return value
    }

    /// Accepts only web destinations, never executable URL schemes.
    func runURL() throws -> String? {
        guard let value = self["--run-url"] else { return nil }
        guard let url = URL(string: value), ["https", "http"].contains(url.scheme?.lowercased()),
            url.host != nil
        else { throw ReportOptionsError.invalidRunURL(value) }
        return value
    }
}
