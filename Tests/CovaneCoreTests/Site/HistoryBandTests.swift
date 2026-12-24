#if canImport(JavaScriptCore)
    import JavaScriptCore
    import Testing

    extension Site {
        @Suite struct HistoryBandTests {
            /// The width of `FakeHistoryPage`'s default chart, and the midpoint between its
            /// two oldest runs, where its two table pages meet.
            private let chartEnd = 808.0
            private let pageBoundary = 44.0

            private func page(after actions: String, runCount: Int = 11) throws -> JSContext {
                let context = try FakeHistoryPage.load(runCount: runCount)
                context.evaluateScript(actions)
                #expect(context.exception == nil)
                return context
            }

            /// The band's left and right edges in the chart's own units.
            private func bandEdges(_ context: JSContext) throws -> [Double] {
                let edges = context.evaluateScript(
                    """
                    (({left, width}) => [parseFloat(left), parseFloat(left) + parseFloat(width)]
                      .map(percent => Math.round(percent / 100 * chartWidth * 10) / 10))(
                      plot.prepended.style)
                    """)
                return try #require(edges?.toArray() as? [Double])
            }

            @Test func theBandCoversTheRunsOfTheFirstPage() throws {
                let context = try page(after: "")

                #expect(try bandEdges(context) == [pageBoundary, chartEnd])
                #expect(!context.evaluateScript("plot.prepended.hidden").toBool())
            }

            @Test(arguments: [
                "older.fire('click')", "plot.key('Home')", "plot.click(4)",
                "plot.fire('pointerenter'); plot.move(4); advance(200)",
                "rows[10].fire('focusin')", "rows[10].fire('pointerenter')",
            ])
            func theBandFollowsTheTableToAnOlderPage(action: String) throws {
                let context = try page(after: action)

                #expect(try bandEdges(context) == [0, pageBoundary])
            }

            @Test func theBandReturnsWithTheNewerPage() throws {
                let context = try page(after: "older.fire('click'); newer.fire('click')")

                #expect(try bandEdges(context) == [pageBoundary, chartEnd])
            }

            @Test func thereIsNoBandWhenTheTableShowsEveryRun() throws {
                let context = try page(after: "", runCount: 10)

                #expect(context.evaluateScript("plot.prepended.hidden").toBool())
            }
        }
    }
#endif
