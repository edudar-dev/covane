import Testing

@testable import CovaneCore

extension Site {
    @Suite struct SourcePageTests {
        /// The markup of line `number`, from its `<tr>` to its `</tr>`.
        private func row(_ number: Int, of page: SourcePage) throws -> Substring {
            let html = page.html
            let start = try #require(html.range(of: "<tr id=\"L\(number)\""))
            let end = try #require(html.range(of: "</tr>", range: start.upperBound..<html.endIndex))
            return html[start.lowerBound..<end.upperBound]
        }

        private func page(
            _ source: String, _ coverage: [LineCoverage], path: String = "Kit/File.swift",
            hasTestsPage: Bool = false
        )
            -> SourcePage
        {
            SourcePage(
                relativePath: path, siteTitle: "Coverage", hasTestsPage: hasTestsPage,
                source: source,
                coverage: coverage)
        }

        @Test func incompleteCoverageShowsBannerWithRelativeTestsLink() {
            let html = SourcePage(
                relativePath: "Kit/Sub/File.swift", siteTitle: "Coverage", hasTestsPage: true,
                source: "let a = 1\n", coverage: [LineCoverage(state: .covered, count: 1)],
                incompleteCoverage: true
            ).html

            #expect(html.contains(#"<p class="incomplete-notice" role="status">"#))
            #expect(html.contains("Tests failed: coverage may be incomplete."))
            #expect(html.contains(#"<a href="../../../tests.html">View test results</a>"#))
        }

        @Test func incompleteCoverageWithoutTestsPageOmitsTestsLink() {
            let html = SourcePage(
                relativePath: "Kit/File.swift", siteTitle: "Coverage", hasTestsPage: false,
                source: "let a = 1\n", coverage: [LineCoverage(state: .covered, count: 1)],
                incompleteCoverage: true
            ).html

            #expect(html.contains("Tests failed: coverage may be incomplete."))
            #expect(!html.contains("View test results"))
        }

        @Test func theGutterReservesEnoughSpaceForEveryLineNumber() {
            let lineCount = 1_001
            let html = page(String(repeating: "x\n", count: lineCount), []).html

            #expect(html.contains(#"<table class="source" style="--line-digits: 4">"#))
        }

        @Test func minimapLinksHaveAccessibleLineDestinations() {
            let html = page(
                "a\nb\n",
                [
                    LineCoverage(state: .covered, count: 1),
                    LineCoverage(state: .missed, count: 0),
                ]
            ).html

            #expect(html.contains(##"href="#L2" aria-label="Jump to line 2""##))
        }

        @Test func thePageGoesUnderCoverageWithAnHTMLSuffix() {
            #expect(page("", []).sitePath == "coverage/Kit/File.swift.html")
        }

        @Test func aFinalLineBreakDoesNotStartAnotherLine() {
            #expect(SourcePage.lineCount(of: "a\nb\n") == 2)
            #expect(SourcePage.lineCount(of: "a\nb") == 2)
            #expect(SourcePage.lineCount(of: "\n") == 1)
            #expect(SourcePage.lineCount(of: "") == 0)
        }

        @Test func eachLineCarriesItsStateAndCount() throws {
            let page = page(
                "a\nb\nc\nd\n",
                [
                    LineCoverage(state: .covered, count: 7),
                    LineCoverage(
                        state: .partlyCovered, count: 2,
                        missedSpans: [ColumnSpan(start: 1, end: nil)]),
                    LineCoverage(state: .missed, count: 0),
                    LineCoverage(state: .notCode, count: nil),
                ])

            #expect(try row(1, of: page).contains(#"class="covered""#))
            #expect(try row(1, of: page).contains(#"<td class="count">7</td>"#))
            #expect(try row(2, of: page).contains(#"class="partly""#))
            #expect(try row(3, of: page).contains(#"class="missed""#))
            #expect(try row(3, of: page).contains(#"<td class="count">0</td>"#))
            #expect(try row(4, of: page).contains(#"class="plain""#))
            #expect(try row(4, of: page).contains(#"<td class="count"></td>"#))
        }

        @Test func linesWithoutCoverageShowAsNotCode() throws {
            let page = page("a\nb\n", [LineCoverage(state: .covered, count: 1)])

            #expect(try row(2, of: page).contains(#"class="plain""#))
        }

        @Test func largeCountsAreShortened() throws {
            let page = page(
                "a\nb\nc\n",
                [
                    LineCoverage(state: .covered, count: 9_999),
                    LineCoverage(state: .covered, count: 12_345),
                    LineCoverage(state: .covered, count: 2_500_000),
                ])

            #expect(try row(1, of: page).contains(">9999<"))
            #expect(try row(2, of: page).contains(">12.3k<"))
            #expect(try row(3, of: page).contains(">2.5M<"))
        }

        @Test func anOverflowedCountIsNotPrinted() throws {
            let page = page("a\n", [LineCoverage(state: .covered, count: UInt64(Int64.max))])

            let markup = try row(1, of: page)

            #expect(!markup.contains("9223372036854775807"))
            #expect(markup.contains(#"<td class="count" title="The counter overflowed"></td>"#))
        }

        @Test func neverRunSpansAreCutAtUTF8Columns() throws {
            // "é" takes columns 6 and 7, so "??" starts at column 10.
            let source = "x = \"é\" ?? y\nx = \"é\" ?? y\n"
            let page = page(
                source,
                [
                    LineCoverage(
                        state: .partlyCovered, count: 1,
                        missedSpans: [ColumnSpan(start: 10, end: 12)]),
                    LineCoverage(
                        state: .partlyCovered, count: 1,
                        missedSpans: [ColumnSpan(start: 13, end: nil)]),
                ])

            #expect(
                try row(1, of: page).contains(#"&quot;é&quot; <span class="unrun">??</span> y"#))
            #expect(try row(2, of: page).contains(#"?? <span class="unrun">y</span>"#))
        }

        @Test func sourceTextIsEscaped() throws {
            let page = page(
                "let a: Array<Int> = b && \"q\"\n", [LineCoverage(state: .covered, count: 1)])

            #expect(try row(1, of: page).contains("Array&lt;Int&gt; = b &amp;&amp; &quot;q&quot;"))
        }

        @Test func linksAreRelativeToThePagesDepth() {
            let html = page("", [], path: "Kit/Sub/File.swift").html

            #expect(html.contains(#"href="../../../report.css""#))
            #expect(html.contains(#"href="../../../index.html""#))
        }

        @Test func theHeaderShowsTheFilesLineTotals() {
            let html = page(
                "a\nb\nc\nd\ne\n",
                [
                    LineCoverage(state: .covered, count: 1),
                    LineCoverage(
                        state: .partlyCovered, count: 1,
                        missedSpans: [ColumnSpan(start: 1, end: nil)]),
                    LineCoverage(state: .covered, count: 1),
                    LineCoverage(state: .missed, count: 0),
                    LineCoverage(state: .notCode, count: nil),
                ]
            ).html

            #expect(html.contains(#"<p class="value percent medium">75.0%</p>"#))
            #expect(html.contains("3 of 4 lines"))
            #expect(html.contains("1 missed"))
            #expect(html.contains("1 partly covered"))
        }

        @Test func thePathIsEscapedInTheTitle() {
            let html = page("", [], path: "Kit/A&B.swift").html

            #expect(html.contains("<title>Kit/A&amp;B.swift"))
        }

        @Test func tiersSplitAtNinetyAndSeventyFivePercent() {
            #expect(CoverageTier(covered: 90, total: 100) == .high)
            #expect(CoverageTier(covered: 89, total: 100) == .medium)
            #expect(CoverageTier(covered: 75, total: 100) == .medium)
            #expect(CoverageTier(covered: 74, total: 100) == .low)
            #expect(CoverageTier(covered: 0, total: 0) == .high)
        }

        @Test func escapingCoversTheCharactersHTMLGivesMeaningTo() {
            #expect(escapingHTML(#"<a href="x">&"#) == "&lt;a href=&quot;x&quot;&gt;&amp;")
        }

        @Test func theMinimapMarksEachRunOfMissesWhereItSitsInTheFile() {
            var coverage = Array(repeating: LineCoverage(state: .covered, count: 1), count: 10)
            coverage[2] = LineCoverage(state: .missed, count: 0)
            coverage[5] = LineCoverage(
                state: .partlyCovered, count: 1, missedSpans: [ColumnSpan(start: 1, end: nil)])
            coverage[6] = LineCoverage(state: .missed, count: 0)

            let html = page(String(repeating: "x\n", count: 10), coverage).html

            #expect(
                html.contains(
                    ##"<a class="mark missed" href="#L3" aria-label="Jump to line 3" style="top: 20.00%; height: 10.00%">"##
                ))
            #expect(
                html.contains(
                    ##"<a class="mark missed" href="#L6" aria-label="Jump to line 6" style="top: 50.00%; height: 20.00%">"##
                ))
            #expect(html.components(separatedBy: #"class="mark"#).count == 3)
        }

        @Test func thePageWithAMinimapIsOneDocument() {
            let html = page("a\n", [LineCoverage(state: .missed, count: 0)]).html

            #expect(html.contains(#"class="minimap""#))
            #expect(html.components(separatedBy: "<!doctype html>").count == 2)
        }

        @Test func aRunOfOnlyPartlyCoveredLinesIsMarkedPartly() {
            let html = page(
                "x\n",
                [
                    LineCoverage(
                        state: .partlyCovered, count: 1,
                        missedSpans: [ColumnSpan(start: 1, end: nil)])
                ]
            ).html

            #expect(html.contains(##"<a class="mark partly" href="#L1""##))
        }

        @Test func aFileWithNothingMissedHasNoMinimap() {
            let html = page("x\n", [LineCoverage(state: .covered, count: 1)]).html

            #expect(!html.contains(#"class="minimap""#))
        }

        @Test func thePageTitleIncludesPathTabAndSiteTitle() {
            let page = SourcePage(
                relativePath: "Kit/File.swift", siteTitle: "Kit & Tools coverage",
                hasTestsPage: false,
                source: "", coverage: [])

            #expect(
                page.html.contains(
                    "<title>Kit/File.swift · Coverage · Kit &amp; Tools coverage</title>"))
        }

        @Test func thePageTitleIncludesCommitAndMessageWhenSupplied() {
            let page = SourcePage(
                relativePath: "Kit/File.swift", siteTitle: "Kit",
                hasTestsPage: false,
                source: "", coverage: [],
                run: ReportHeader(commit: "abcdef123456", subject: "Fix edge case"))

            #expect(
                page.html.contains(
                    "<title>Kit/File.swift · Coverage · abcdef1 · Fix edge case · Kit</title>"))
        }

        @Test func theHeaderShowsTheProjectNameAndTabsBackToTheSiteRoot() {
            let html = page("x\n", [], path: "Kit/Deep/File.swift", hasTestsPage: true).html

            #expect(html.contains("<h1"))
            #expect(
                html.withPlainTabs.contains(
                    #"<a href="../../../index.html" aria-current="page">Coverage</a>"#))
            #expect(html.withPlainTabs.contains(#"<a href="../../../tests.html">Tests</a>"#))
        }

        @Test func theHeaderShowsThePagePathUnderTheTabsWithTheFileNameApart() throws {
            let html = page("x\n", [], path: "Kit/Deep/File & Co.swift").html

            let tabs = try #require(html.range(of: #"class="tabs""#))
            let path = try #require(
                html.range(
                    of:
                        #"<h2 class="path"><span class="dir">Kit/Deep/</span><span class="file">File &amp; Co.swift</span></h2>"#
                ))
            #expect(tabs.lowerBound < path.lowerBound)
        }

        @Test func aFileAtTheTopOfTheSourcesFolderHasNoDirectoryPart() {
            let html = page("x\n", [], path: "File.swift").html

            #expect(html.contains(#"<h2 class="path"><span class="file">File.swift</span></h2>"#))
        }

        @Test func aReturnLinkGoesBackToTheCoverageIndexAboveThePath() throws {
            let html = page("x\n", [], path: "Kit/Deep/File.swift").html

            let link = try #require(
                html.range(of: #"<a class="back" href="../../../index.html">"#))
            let path = try #require(html.range(of: #"<h2 class="path">"#))
            #expect(link.lowerBound < path.lowerBound)
        }

        @Test func theCoverageTabStaysTheCurrentOneAlongsideTheReturnLink() {
            let html = page("x\n", []).html

            #expect(
                html.withPlainTabs.contains(
                    #"<a href="../../index.html" aria-current="page">Coverage</a>"#))
        }

        @Test func withoutATestsPageTheHeaderHasNoTestsTab() {
            #expect(!page("x\n", []).html.contains("tests.html"))
        }

        @Test func codeCellsPreserveLiteralWhitespaceWithoutTemplateIndentation() throws {
            let source = "    let indented = 1\n\t\ttabbed  \n\n"
            let page = page(
                source,
                [
                    LineCoverage(state: .covered, count: 1),
                    LineCoverage(state: .covered, count: 1),
                    LineCoverage(state: .notCode, count: nil),
                ])

            #expect(try row(1, of: page).contains("<code>    let indented = 1</code>"))
            #expect(try row(2, of: page).contains("<code>\t\ttabbed  </code>"))
            #expect(try row(3, of: page).contains("<code></code>"))
        }

        @Test func theHeaderShowsRegionTotalsWhenProvided() {
            let page = SourcePage(
                relativePath: "Kit/File.swift", siteTitle: "Coverage", hasTestsPage: false,
                source: "a\n", coverage: [LineCoverage(state: .covered, count: 1)],
                regions: CoverageCount(total: 10, covered: 8))
            let html = page.html

            #expect(html.contains(#"<p class="value percent medium">80.0%</p>"#))
            #expect(html.contains("8 of 10 regions · 2 missed"))
        }

        @Test func countsCRLFLineEndingsAsSeparateLines() {
            #expect(SourcePage.lineCount(of: "let a = 1\r\nlet b = 2\r\n") == 2)
        }

    }
}
