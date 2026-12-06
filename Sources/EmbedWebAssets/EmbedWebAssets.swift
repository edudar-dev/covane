import Foundation

/// Generates `EmbeddedWebAssets.swift` from static web assets under `Sources/CovaneCore/Web`.
@main
enum EmbedWebAssets {
    static func main() throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 3 else {
            throw GenerationError.invalidArguments
        }
        let webDirectory = URL(fileURLWithPath: arguments[1], isDirectory: true)
        let outputFile = URL(fileURLWithPath: arguments[2])
        let scripts = try loadScripts(
            in: webDirectory.appendingPathComponent("Scripts", isDirectory: true))
        let stylesheet = try loadStylesheet(
            in: webDirectory.appendingPathComponent("Styles", isDirectory: true))
        let templates = try loadTemplates(
            in: webDirectory.appendingPathComponent("Templates", isDirectory: true))
        let generated = renderSwiftSource(
            scripts: scripts, stylesheet: stylesheet, templates: templates)
        try FileManager.default.createDirectory(
            at: outputFile.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try generated.write(to: outputFile, atomically: true, encoding: .utf8)
    }

    private struct ScriptAsset {
        let propertyName: String
        let content: String
    }

    private struct TemplateAsset {
        let key: String
        let content: String
    }

    private enum GenerationError: Error, CustomStringConvertible {
        case invalidArguments
        case unreadableAsset(URL)
        case invalidPropertyName(String)

        var description: String {
            switch self {
            case .invalidArguments:
                "usage: EmbedWebAssets <web-directory> <output-file>"
            case .unreadableAsset(let url):
                "Could not read UTF-8 web asset at \(url.path)"
            case .invalidPropertyName(let filename):
                "Could not derive a Swift property name from \(filename)"
            }
        }
    }

    private static func loadScripts(in directory: URL) throws -> [ScriptAsset] {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else {
            return []
        }
        let files = try manager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        return
            try files
            .filter { $0.pathExtension == "js" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map { file in
                let stem = file.deletingPathExtension().lastPathComponent
                let propertyName = camelCaseIdentifier(from: stem)
                guard !propertyName.isEmpty else {
                    throw GenerationError.invalidPropertyName(file.lastPathComponent)
                }
                let raw = try readUTF8(at: file)
                return ScriptAsset(
                    propertyName: propertyName, content: trimmingTrailingNewline(raw))
            }
    }

    private static func loadStylesheet(in directory: URL) throws -> String {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else {
            return ""
        }
        let files = try manager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )
        let sections =
            try files
            .filter { $0.pathExtension == "css" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
            .map { file in
                trimmingTrailingNewline(try readUTF8(at: file))
            }
        return sections.joined(separator: "\n")
    }

    private static func loadTemplates(in directory: URL) throws -> [TemplateAsset] {
        let manager = FileManager.default
        guard
            manager.fileExists(atPath: directory.path),
            let enumerator = manager.enumerator(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
        else {
            return []
        }
        let basePath = directory.standardizedFileURL.path
        let prefix = basePath.hasSuffix("/") ? basePath : basePath + "/"
        var templates: [TemplateAsset] = []
        for case let fileURL as URL in enumerator {
            let isRegularFile =
                (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            guard isRegularFile, fileURL.pathExtension == "mustache" else { continue }
            let filePath = fileURL.standardizedFileURL.path
            let relativePath =
                filePath.hasPrefix(prefix)
                ? String(filePath.dropFirst(prefix.count))
                : fileURL.lastPathComponent
            let key = String(relativePath.dropLast(".mustache".count))
            let content = trimmingTrailingNewline(try readUTF8(at: fileURL))
            templates.append(TemplateAsset(key: key, content: content))
        }
        return templates.sorted { $0.key < $1.key }
    }

    private static func readUTF8(at url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) else {
            throw GenerationError.unreadableAsset(url)
        }
        return text.replacingOccurrences(of: "\r\n", with: "\n")
    }

    private static func trimmingTrailingNewline(_ text: String) -> String {
        var result = text
        if result.hasSuffix("\r\n") {
            result.removeLast(2)
        } else if result.hasSuffix("\n") {
            result.removeLast()
        }
        return result
    }

    private static func camelCaseIdentifier(from stem: String) -> String {
        let parts = stem.split { !$0.isLetter && !$0.isNumber }
        guard let first = parts.first else { return "" }
        let tail = parts.dropFirst().map { part in
            part.prefix(1).uppercased() + part.dropFirst()
        }
        return first.lowercased() + tail.joined()
    }

    private static func renderSwiftSource(
        scripts: [ScriptAsset], stylesheet: String, templates: [TemplateAsset]
    ) -> String {
        let scriptProperties = scripts.map { script in
            "        static let \(script.propertyName) = \(rawMultilineLiteral(script.content))"
        }.joined(separator: "\n\n")
        let templatesLiteral: String
        if templates.isEmpty {
            templatesLiteral = "[:]"
        } else {
            let entries = templates.map { template in
                "        \(String(reflecting: template.key)): \(rawMultilineLiteral(template.content))"
            }.joined(separator: ",\n")
            templatesLiteral = "[\n\(entries)\n    ]"
        }
        return """
            // Generated by EmbedWebAssets. Do not edit.

            enum EmbeddedWebAssets: Sendable {
                static let stylesheet = \(rawMultilineLiteral(stylesheet))

                static let templates: [String: String] = \(templatesLiteral)

                enum Scripts {
            \(scriptProperties)
                }
            }
            """
    }

    /// Wraps `content` in `#"""..."""#`, adding `#` characters until neither a closing
    /// delimiter nor a raw interpolation sequence appears inside `content`.
    private static func rawMultilineLiteral(_ content: String) -> String {
        var hashCount = 1
        while content.contains(#""""# + String(repeating: "#", count: hashCount))
            || content.contains(#"\"# + String(repeating: "#", count: hashCount))
        {
            hashCount += 1
        }
        let hashes = String(repeating: "#", count: hashCount)
        return """
            \(hashes)\"\"\"
            \(content)
            \"\"\"\(hashes)
            """
    }
}
