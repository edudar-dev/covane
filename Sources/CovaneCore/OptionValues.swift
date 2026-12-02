/// The `--option value` pairs of a command whose options each take one value, once.
struct OptionValues {
    private var values: [String: String] = [:]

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
            values[option] = arguments[index + 1]
            index += 2
        }
    }

    subscript(option: String) -> String? { values[option] }

    func required(_ option: String) throws -> String {
        guard let value = values[option] else { throw ReportOptionsError.missingOption(option) }
        return value
    }
}
