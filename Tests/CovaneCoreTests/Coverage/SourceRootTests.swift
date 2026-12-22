import CovaneCore
import Foundation
import Testing

extension Coverage {
    @Suite struct SourceRootTests {
        private func export(_ filePaths: [String]) throws -> CoverageExport {
            let entries = filePaths.map { path in
                let escaped = path.replacingOccurrences(of: "\\", with: "\\\\")
                return
                    #"{"filename": "\#(escaped)", "segments": [[1, 1, 1, true, true, false], [1, 2, 0, false, false, false]]}"#
            }
            let json =
                #"{"type": "llvm.coverage.json.export", "version": "3.0.1", "data": [{"files": ["#
                + entries.joined(separator: ",") + "]}]}"
            return try CoverageExport(json: Data(json.utf8))
        }

        @Test func normalizesWindowsBackslashesAndDriveLetterCase() throws {
            let root = try SourceRoot(#"C:\repo\Sources"#)
            let site = try CoverageSite(
                export: export([#"c:\repo\Sources\Core\File.swift"#]),
                sourceRoots: [root],
                title: "Covane",
                tests: nil,
                commit: nil,
                date: Date(timeIntervalSince1970: 0),
                readSource: { _ in "let x = 1" }
            )

            #expect(site.files.map(\.path).contains("coverage/Core/File.swift.html"))
        }

        @Test func labelledWindowsSourceRootUsesForwardSlashes() throws {
            let root = try SourceRoot(#"App=D:\work\App\"#)
            let site = try CoverageSite(
                export: export([#"d:/work/App/Main.swift"#]),
                sourceRoots: [root],
                title: "Covane",
                tests: nil,
                commit: nil,
                date: Date(timeIntervalSince1970: 0),
                readSource: { _ in "let x = 1" }
            )

            #expect(site.files.map(\.path).contains("coverage/App/Main.swift.html"))
        }

        #if os(macOS)
            @Test(arguments: ["tmp", "var", "etc"])
            func matchesMacOSPrivateAliasInEitherSpelling(folder: String) throws {
                let spellings = ["/\(folder)/repo/Sources", "/private/\(folder)/repo/Sources"]
                for root in spellings {
                    for file in spellings {
                        let site = try CoverageSite(
                            export: export(["\(file)/Core/File.swift"]),
                            sourceRoots: [SourceRoot(folder: root)],
                            title: "Covane",
                            tests: nil,
                            commit: nil,
                            date: Date(timeIntervalSince1970: 0),
                            readSource: { _ in "let x = 1" }
                        )

                        #expect(site.files.map(\.path).contains("coverage/Core/File.swift.html"))
                    }
                }
            }
        #endif

        @Test func detectsOverlappingWindowsSourceRootsAcrossSeparatorsAndDriveCase() throws {
            let parent = SourceRoot(folder: #"C:\repo\Sources"#)
            let child = SourceRoot(folder: #"c:/repo/Sources/Sub"#)
            let coverageExport = try export([])

            #expect(
                throws: CoverageSiteError.overlappingSourceRoots(
                    first: parent.folder, second: child.folder)
            ) {
                _ = try CoverageSite(
                    export: coverageExport,
                    sourceRoots: [parent, child],
                    title: "Covane",
                    tests: nil,
                    commit: nil,
                    date: Date(timeIntervalSince1970: 0),
                    readSource: { _ in "" }
                )
            }
        }
    }
}
