import CovaneCore
import Testing

@Suite("Testing") enum TestingSuites {}

extension TestingSuites {
    @Suite struct JUnitFolderTests {
        @Test func junitFileInputIsReadAsItIs() throws {
            let input = try JUnitInput("unit=results/tests.xml")
            #expect(try input.files(at: .file) == [input])
        }

        @Test func junitMissingXMLFileIsLeftForReadingToRefuse() throws {
            let input = try JUnitInput("results/tests.xml")
            #expect(try input.files(at: .nothing) == [input])
        }

        @Test func junitFolderYieldsItsXMLFilesInNameOrder() throws {
            let found = JUnitPath.folder(fileNames: ["b.xml", "notes.txt", "a.xml", "c.xml.bak"])
            let files = try JUnitInput("build/results").files(at: found)
            #expect(files.map(\.path) == ["build/results/a.xml", "build/results/b.xml"])
            #expect(files.map(\.label) == [nil, nil])
        }

        @Test func junitFolderLabelAppliesToEveryFile() throws {
            let found = JUnitPath.folder(fileNames: ["a.xml", "b.xml"])
            let files = try JUnitInput("unit=results/").files(at: found)
            #expect(
                files == [
                    try JUnitInput("unit=results/a.xml"), try JUnitInput("unit=results/b.xml"),
                ])
        }

        @Test func junitMissingFolderIsRefused() throws {
            let input = try JUnitInput("unit=build/results")
            #expect(throws: JUnitFolderError.missing(path: "build/results")) {
                try input.files(at: .nothing)
            }
        }

        @Test func junitFolderWithoutXMLFilesIsRefused() throws {
            let input = try JUnitInput("build/results")
            #expect(throws: JUnitFolderError.noXMLFiles(path: "build/results")) {
                try input.files(at: .folder(fileNames: ["notes.txt"]))
            }
        }

        @Test func junitFolderErrorsNameThePath() {
            #expect(
                JUnitFolderError.missing(path: "build/results").description
                    == "There is no JUnit folder at build/results.")
            #expect(
                JUnitFolderError.noXMLFiles(path: "build/results").description
                    == "There is no .xml file in the JUnit folder build/results.")
        }
    }
}
