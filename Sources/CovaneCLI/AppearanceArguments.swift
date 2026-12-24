import CovaneCore
import Foundation

/// Separates branding options from the command's own argument pairs before reading settings.
struct AppearanceArguments {
    let commandArguments: [String]
    private let overrides: [String: String]
    private let configPath: String?

    init(_ arguments: [String]) throws {
        let keys = ReportAppearance.optionKeys.union(["config"])
        var rest: [String] = []
        var values: [String: String] = [:]
        for index in stride(from: 0, to: arguments.count, by: 2) {
            let option = arguments[index]
            let key = String(option.dropFirst(2))
            if option.hasPrefix("--"), keys.contains(key) {
                guard index + 1 < arguments.count else {
                    throw ReportOptionsError.missingValue(option: option)
                }
                values[key] = arguments[index + 1]
            } else {
                rest.append(contentsOf: arguments[index..<min(index + 2, arguments.count)])
            }
        }
        commandArguments = rest
        configPath = values.removeValue(forKey: "config")
        try ReportAppearance.validateOptions(values)
        overrides = values
    }

    func load(warn: (String) -> Void = warn) throws -> ReportAppearance {
        let path = configPath ?? ".covane.json"
        let configURL = URL(fileURLWithPath: path)
        let settings: Data?
        do {
            settings = try Data(contentsOf: configURL)
        } catch let error as CocoaError where configPath == nil && error.code == .fileReadNoSuchFile
        {
            settings = nil
        } catch {
            throw CommandError(
                message: "cannot read report settings: \(error.localizedDescription)")
        }
        let appearance = try ReportAppearance(settings: settings, overrides: overrides) {
            source in
            let url: URL
            switch source {
            case .option(let path): url = URL(fileURLWithPath: path)
            case .settings(let path):
                url = URL(fileURLWithPath: path, relativeTo: configURL.deletingLastPathComponent())
            }
            return try Data(contentsOf: url)
        }
        appearance.warnings.forEach(warn)
        return appearance
    }
}
