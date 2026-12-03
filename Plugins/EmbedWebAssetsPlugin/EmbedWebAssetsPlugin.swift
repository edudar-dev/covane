import Foundation
import PackagePlugin

@main
struct EmbedWebAssetsPlugin: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] {
        let tool = try context.tool(named: "EmbedWebAssets")
        let webDirectory = context.package.directoryURL
            .appendingPathComponent("Sources", isDirectory: true)
            .appendingPathComponent(target.name, isDirectory: true)
            .appendingPathComponent("Web", isDirectory: true)
        let outputFile = context.pluginWorkDirectoryURL.appendingPathComponent(
            "EmbeddedWebAssets.swift")
        let inputFiles = Self.collectFiles(in: webDirectory)
        return [
            .buildCommand(
                displayName: "Embedding web assets for \(target.name)",
                executable: tool.url,
                arguments: [webDirectory.path, outputFile.path],
                inputFiles: inputFiles,
                outputFiles: [outputFile]
            )
        ]
    }

    private static func collectFiles(in directory: URL) -> [URL] {
        let manager = FileManager.default
        guard
            let enumerator = manager.enumerator(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey],
                options: [.skipsHiddenFiles]
            )
        else {
            return []
        }
        var files: [URL] = []
        for case let fileURL as URL in enumerator {
            let isRegularFile =
                (try? fileURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
            if isRegularFile {
                files.append(fileURL)
            }
        }
        return files.sorted { $0.path < $1.path }
    }
}
