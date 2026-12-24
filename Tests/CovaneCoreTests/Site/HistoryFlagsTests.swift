#if canImport(JavaScriptCore)
    import JavaScriptCore
    import Testing

    @testable import CovaneCore

    extension Site {
        @Suite struct HistoryFlagsTests {
            private let flagWidth = 40.0
            private let flagHeight = 20.0
            private let chartWidth = 400.0
            /// Matches the script's `gapPx`.
            private let gap = 2.0

            /// The script running on a stand-in chart, drawn one pixel to the unit in a
            /// strip of the same width, whose flags are all `flagWidth` by `flagHeight`.
            /// - Parameter runs: each run's position and its line change as the table words
            ///   it, or nil where the table shows none; oldest first.
            private func chart(_ runs: [(position: Double, change: String?)]) throws -> JSContext {
                let context = try #require(JSContext())
                let positions = runs.map { String($0.position) }.joined(separator: " ")
                let changes = runs.map { $0.change.map { "'\($0)'" } ?? "null" }
                    .joined(separator: ",")
                context.evaluateScript(
                    """
                    const chartWidth = \(chartWidth);
                    let drawnWidth = chartWidth;
                    const listeners = {}, log = [];
                    const addEventListener = (name, fn) => { listeners[name] = fn };
                    class Event { constructor(type) { this.type = type } }
                    const element = () => ({
                      style: {}, attributes: {}, children: [], events: {},
                      offsetWidth: \(flagWidth), offsetHeight: \(flagHeight),
                      get clientWidth() { return drawnWidth },
                      setAttribute(name, value) { this.attributes[name] = value },
                      addEventListener(name, fn) { this.events[name] = fn },
                      append(...children) { this.children.push(...children) }
                    });
                    const rows = [\(changes)].map((change, run) => {
                      const up = change?.startsWith('+');
                      const found = {
                        '.lines .change': change && {textContent: change,
                          className: `change ${up ? 'up' : 'down'}`},
                        '.commit a': {textContent: `commit${run}`},
                        '.subject': {textContent: run === 1 ? '' : `message ${run}`}
                      };
                      return {querySelector: selector => found[selector],
                        dispatchEvent: event => log.push(`${event.type} ${run}`),
                        scrollIntoView: options => log.push(`scroll ${options.block} ${run}`)};
                    }).reverse();
                    const svg = {viewBox: {baseVal: {width: chartWidth}},
                      getBoundingClientRect: () => ({width: drawnWidth})};
                    const plot = {dataset: {positions: '\(positions)'}, querySelector: () => svg};
                    const trendPlot = {prepend(node) { this.first = node }};
                    const document = {
                      querySelector: selector =>
                        ({'.trend-data': plot, '.trend-plot': trendPlot})[selector],
                      querySelectorAll: () => rows, createElement: element};
                    const resize = width => { drawnWidth = width; listeners.resize() };
                    const flags = () => trendPlot.first.children;
                    """)
                context.evaluateScript(EmbeddedWebAssets.Scripts.historyFlags)
                #expect(context.exception == nil)
                return context
            }

            private func strings(_ context: JSContext, _ script: String) throws -> [String] {
                try #require(context.evaluateScript(script)?.toArray() as? [String])
            }

            private func numbers(_ context: JSContext, _ script: String) throws -> [Double] {
                try #require(context.evaluateScript(script)?.toArray() as? [Double])
            }

            private func lefts(_ context: JSContext) throws -> [Double] {
                try numbers(context, "flags().map(flag => parseFloat(flag.style.left))")
            }

            /// How far above the strip's bottom, beside the chart, each flag sits.
            private func bottoms(_ context: JSContext) throws -> [Double] {
                try numbers(context, "flags().map(flag => parseFloat(flag.style.bottom))")
            }

            private func stripHeight(_ context: JSContext) throws -> Double {
                try #require(context.evaluateScript("parseFloat(trendPlot.first.style.height)"))
                    .toDouble()
            }

            private var pitch: Double { flagHeight + gap }

            @Test func runsThatMovedByAPointOrMoreAreFlaggedWithTheAmount() throws {
                let context = try chart([
                    (50, nil), (100, "+1.0"), (150, "+0.9"), (200, "-12.5"), (250, "0.0"),
                    (300, "-0.9"), (350, "-1.0"),
                ])

                #expect(
                    try strings(context, "flags().map(flag => flag.textContent)")
                        == ["▲1.0", "▼12.5", "▼1.0"])
            }

            @Test func aFlagTakesTheTableChangeColourClasses() throws {
                let context = try chart([(100, "+2.0"), (200, "-2.0")])

                #expect(
                    try strings(context, "flags().map(flag => flag.className)")
                        == ["change up trend-flag", "change down trend-flag"])
            }

            @Test func hoveringShowsTheCommitMessageOrTheCommitWithoutOne() throws {
                let context = try chart([(100, "+2.0"), (200, "-2.0")])

                #expect(
                    try strings(context, "flags().map(flag => flag.title)")
                        == ["message 0", "commit1"])
            }

            @Test func aFlagIsAButtonNamingTheMoveAndItsCommit() throws {
                let context = try chart([(100, "+2.0"), (200, "-2.0")])

                #expect(
                    try strings(context, "flags().map(flag => flag.attributes['aria-label'])")
                        == [
                            "Line coverage up 2.0 points, commit0: message 0",
                            "Line coverage down 2.0 points, commit1",
                        ])
                #expect(
                    try strings(context, "flags().map(flag => flag.type)")
                        == ["button", "button"])
            }

            @Test func selectingAFlagSelectsItsRunAndBringsItsRowIntoView() throws {
                let context = try chart([(100, nil), (200, "-2.0")])

                context.evaluateScript("flags()[0].events.click()")

                #expect(try strings(context, "log") == ["run-select 1", "scroll nearest 1"])
            }

            @Test func aFlagIsCentredOnItsRunAndStaysInsideTheStrip() throws {
                let context = try chart([(4, "+2.0"), (200, "+2.0"), (396, "+2.0")])

                #expect(try lefts(context) == [0, 180, 360])
                #expect(try bottoms(context) == [0, 0, 0])
                #expect(try stripHeight(context) == flagHeight)
            }

            @Test func flagsThatWouldCollideStackAboveTheChart() throws {
                let context = try chart([(100, "+2.0"), (130, "+2.0"), (200, "+2.0")])

                #expect(try bottoms(context) == [0, pitch, 0])
                #expect(try stripHeight(context) == flagHeight + pitch)
            }

            @Test func flagsCloserThanTheGapStack() throws {
                let context = try chart([
                    (100, "+2.0"), (100 + flagWidth + gap - 1, "+2.0"),
                ])

                #expect(try bottoms(context) == [0, pitch])
            }

            @Test func aRowIsAddedRatherThanLettingFlagsOverlap() throws {
                let context = try chart([(100, "+2.0"), (110, "+2.0"), (120, "+2.0")])

                #expect(try bottoms(context) == [0, pitch, 2 * pitch])
                #expect(try stripHeight(context) == flagHeight + 2 * pitch)
            }

            @Test func resizingLaysTheFlagsOutAgain() throws {
                let context = try chart([(100, "+2.0"), (200, "+2.0")])

                context.evaluateScript("resize(chartWidth / 4)")
                #expect(try lefts(context) == [5, 30])
                #expect(try bottoms(context) == [0, pitch])

                context.evaluateScript("resize(chartWidth)")
                #expect(try bottoms(context) == [0, 0])
                #expect(try stripHeight(context) == flagHeight)
            }

            @Test func thereIsNoStripWithoutAMoveToFlag() throws {
                let context = try chart([(100, nil), (200, "+0.5")])

                #expect(context.evaluateScript("trendPlot.first === undefined").toBool())
            }
        }
    }
#endif
