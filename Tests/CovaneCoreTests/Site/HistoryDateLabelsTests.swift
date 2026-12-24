#if canImport(JavaScriptCore)
    import JavaScriptCore
    import Testing

    @testable import CovaneCore

    extension Site {
        @Suite struct HistoryDateLabelsTests {
            private let labelWidth = 40.0
            private let chartWidth = 400.0

            /// The script running on a stand-in chart, drawn one pixel to the unit, whose
            /// labels are all `labelWidth` wide. `resize` redraws it at another width.
            /// - Parameter runs: each run's position and local time as `new Date` arguments,
            ///   oldest first.
            private func chart(_ runs: [(position: Double, date: String)]) throws -> JSContext {
                let context = try #require(JSContext())
                let positions = runs.map { String($0.position) }.joined(separator: " ")
                let dates = runs.map { "new Date(\($0.date)).toISOString()" }
                    .joined(separator: ",")
                context.evaluateScript(
                    """
                    const chartWidth = \(chartWidth), labelWidth = \(labelWidth);
                    let drawnWidth = chartWidth, observer;
                    const element = () => ({
                      style: {}, attributes: {}, children: [], hidden: false,
                      get offsetWidth() { return this.hidden ? 0 : labelWidth },
                      get clientWidth() { return drawnWidth },
                      setAttribute(name, value) { this.attributes[name] = value },
                      append(...children) { this.children.push(...children) }
                    });
                    const svg = {viewBox: {baseVal: {width: chartWidth}},
                      getBoundingClientRect: () => ({width: drawnWidth})};
                    const plot = {dataset: {positions: '\(positions)'},
                      querySelector: () => svg, after(node) { this.next = node }};
                    const times = [\(dates)].reverse().map(dateTime => ({dateTime}));
                    const document = {querySelector: () => plot,
                      querySelectorAll: () => times, createElement: element};
                    class ResizeObserver {
                      constructor(callback) { observer = callback }
                      observe() { observer() }
                    }
                    const resize = width => { drawnWidth = width; observer() };
                    const shown = () => plot.next.children.filter(label => !label.hidden);
                    """)
                context.evaluateScript(EmbeddedWebAssets.Scripts.historyDateLabels)
                #expect(context.exception == nil)
                return context
            }

            private func leftEdges(_ context: JSContext) throws -> [Double] {
                let edges = context.evaluateScript(
                    "shown().map(label => parseFloat(label.style.left))")
                return try #require(edges?.toArray() as? [Double])
            }

            @Test func theFirstRunOfEachDayIsDatedUnderItsPosition() throws {
                let context = try chart([
                    (50, "2026, 11, 1, 9"), (100, "2026, 11, 1, 15"), (200, "2026, 11, 2, 9"),
                    (300, "2026, 11, 4, 9"), (350, "2026, 11, 4, 10"),
                ])

                #expect(try leftEdges(context) == [30, 180, 280])
                let isDatedByTheRun = context.evaluateScript(
                    """
                    shown()[1].textContent === new Intl.DateTimeFormat(undefined,
                      {month: 'short', day: 'numeric'}).format(new Date(2026, 11, 2))
                    """)
                #expect(isDatedByTheRun?.toBool() == true)
            }

            @Test func aDayRunsFromMidnightToMidnightInTheViewersTimeZone() throws {
                let context = try chart([
                    (100, "2026, 11, 1, 0, 30"), (200, "2026, 11, 1, 23, 30"),
                    (300, "2026, 11, 2, 0, 30"),
                ])

                #expect(try leftEdges(context) == [80, 280])
            }

            @Test func theOutermostLabelsStayInsideTheChart() throws {
                let context = try chart([(4, "2026, 11, 1"), (396, "2026, 11, 2")])

                #expect(try leftEdges(context) == [0, 360])
            }

            @Test func aLabelCollidingWithTheOneShownBeforeItIsLeftOut() throws {
                let context = try chart([
                    (100, "2026, 11, 1"), (130, "2026, 11, 2"), (160, "2026, 11, 3"),
                ])

                #expect(try leftEdges(context) == [80, 140])
            }

            @Test func resizingLaysTheLabelsOutAgain() throws {
                let context = try chart([
                    (100, "2026, 11, 1"), (200, "2026, 11, 2"), (300, "2026, 11, 3"),
                ])

                context.evaluateScript("resize(chartWidth / 4)")
                #expect(try leftEdges(context) == [5, 55])

                context.evaluateScript("resize(chartWidth)")
                #expect(try leftEdges(context) == [80, 180, 280])
            }

            @Test func theLabelsAreHiddenFromScreenReadersWhichHaveTheTable() throws {
                let context = try chart([(100, "2026, 11, 1")])

                #expect(
                    context.evaluateScript("plot.next.attributes['aria-hidden']").toString()
                        == "true")
            }
        }
    }
#endif
