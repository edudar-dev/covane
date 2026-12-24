#if canImport(JavaScriptCore)
    import JavaScriptCore
    import Testing

    extension Site {
        @Suite struct HistoryPageSizeTests {
            private let runCount = 30

            private func page(after actions: String, runCount: Int? = nil) throws -> JSContext {
                let context = try FakeHistoryPage.load(runCount: runCount ?? self.runCount)
                context.evaluateScript(actions)
                #expect(context.exception == nil)
                return context
            }

            /// The height of a window with room for so many single-line rows and the paging
            /// controls.
            private func window(fitting rows: Int) -> Int {
                FakeHistoryPage.chromeHeight + FakeHistoryPage.pagerHeight
                    + rows * FakeHistoryPage.rowHeight
            }

            private func tablePage(_ context: JSContext) -> String {
                context.evaluateScript("count.textContent").toString()
            }

            private func shownRanks(_ context: JSContext) throws -> [Int] {
                let ranks = context.evaluateScript(
                    "rows.flatMap((row, rank) => row.hidden ? [] : [rank])")
                return try #require(ranks?.toArray() as? [Int])
            }

            private func readoutRun(_ context: JSContext) -> String {
                context.evaluateScript(
                    "readout.children.find(view => view.classList.match).children[0].textContent"
                ).toString()
            }

            @Test func aTallWindowShowsAsManyRunsAsFit() throws {
                let context = try page(after: "resize(\(window(fitting: 14)))")

                #expect(tablePage(context) == "1–14 of 30")
                #expect(try shownRanks(context) == Array(0..<14))
            }

            @Test func aRunThatOnlyPartlyFitsIsLeftForTheNextPage() throws {
                let context = try page(after: "resize(\(window(fitting: 14) - 1))")

                #expect(tablePage(context) == "1–13 of 30")
            }

            @Test func aShortWindowStillShowsTenRuns() throws {
                let context = try page(after: "resize(\(window(fitting: 3)))")

                #expect(tablePage(context) == "1–10 of 30")
                #expect(try shownRanks(context) == Array(0..<10))
            }

            @Test func thereAreNoControlsWhenEveryRunFitsWithoutThem() throws {
                let height = FakeHistoryPage.chromeHeight + 12 * FakeHistoryPage.rowHeight
                let context = try page(after: "resize(\(height))", runCount: 12)

                #expect(context.evaluateScript("pages.hidden").toBool())
                #expect(try shownRanks(context) == Array(0..<12))
            }

            @Test func theControlsTakeTheirRoomWhenTheRunsDoNotAllFit() throws {
                let height = FakeHistoryPage.chromeHeight + 12 * FakeHistoryPage.rowHeight - 1
                let context = try page(after: "resize(\(height))", runCount: 12)

                #expect(!context.evaluateScript("pages.hidden").toBool())
                #expect(tablePage(context) == "1–10 of 12")
            }

            /// Four rows of two lines each, then single lines.
            private let wrappedNewestRows = "rows.slice(0, 4).forEach(row => row.height *= 2);"

            @Test func wrappedRowsTakeTheirOwnHeightFromTheirPageOnly() throws {
                let context = try page(
                    after: "\(wrappedNewestRows) resize(\(window(fitting: 16)))")

                #expect(tablePage(context) == "1–12 of 30")
                context.evaluateScript("older.fire('click')")
                #expect(tablePage(context) == "13–28 of 30")
            }

            @Test func steppingBetweenPagesOfDifferentSizesSelectsTheirNewestRun() throws {
                let context = try page(
                    after: """
                        \(wrappedNewestRows) resize(\(window(fitting: 16)));
                        older.fire('click')
                        """)

                #expect(readoutRun(context) == "run-12")
                context.evaluateScript("older.fire('click'); newer.fire('click')")
                #expect(readoutRun(context) == "run-12")
                context.evaluateScript("newer.fire('click')")
                #expect(readoutRun(context) == "run-0")
                #expect(tablePage(context) == "1–12 of 30")
            }

            @Test func aPageHoldsTenRunsEvenWhenWrappedRowsOverflowTheWindow() throws {
                let context = try page(
                    after: "rows.forEach(row => row.height *= 3); resize(\(window(fitting: 14)))")

                #expect(tablePage(context) == "1–10 of 30")
            }

            @Test func resizingKeepsTheSelectedRunOnTheShownPage() throws {
                let context = try page(after: "plot.key('Home'); resize(\(window(fitting: 14)))")

                #expect(tablePage(context) == "29–30 of 30")
                #expect(try shownRanks(context) == [28, 29])
                context.evaluateScript("resize(\(window(fitting: 3)))")
                #expect(tablePage(context) == "21–30 of 30")
                #expect(readoutRun(context) == "run-29")
            }

            @Test func theBandCoversTheRunsOfTheRefittedPage() throws {
                let context = try page(after: "resize(\(window(fitting: 14)))")

                // Halfway between the fifteenth and fourteenth newest runs.
                let edge =
                    Double(FakeHistoryPage.chartPadding)
                    + (Double(runCount - 14) - 0.5) * Double(FakeHistoryPage.runSpacing)
                #expect(
                    context.evaluateScript(
                        "plot.prepended.style.left === `${\(edge) / chartWidth * 100}%`"
                    ).toBool())
            }

            @Test func theBandGoesWhenAResizeFitsEveryRun() throws {
                let context = try page(after: "resize(\(window(fitting: runCount)))")

                #expect(context.evaluateScript("plot.prepended.hidden").toBool())
            }

            // Later scripts, and a return from the back/forward cache, change the page
            // without a resize.
            @Test func theRoomIsMeasuredAgainWhenThePageIsShown() throws {
                let context = try page(
                    after: """
                        resize(\(window(fitting: 14)));
                        chromeHeight += rowHeight; listeners.pageshow()
                        """)

                #expect(tablePage(context) == "1–13 of 30")
            }
        }
    }
#endif
