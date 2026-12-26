#if canImport(JavaScriptCore)
    import JavaScriptCore
    import Testing

    @testable import CovaneCore

    /// The History script running on a stand-in for its page: by default eleven runs, charted
    /// 80 px apart from x = 4 (`run-10`) to x = 804 (`run-0`, the newest), in a window too
    /// short for more than the ten runs a page always holds. Time passes only through
    /// `advance`, so rests are deterministic. `resize` changes the window's height.
    enum FakeHistoryPage {
        static let runSpacing = 80
        static let chartPadding = 4
        static let rowHeight = 20
        /// Everything on the page but the rows and the paging controls.
        static let chromeHeight = 300
        static let pagerHeight = 30

        static func load(runCount: Int = 11, pointsJSON: String = "[]") throws -> JSContext {
            let context = try #require(JSContext())
            let positions = (0..<runCount).map { chartPadding + $0 * runSpacing }
            let width = chartPadding * 2 + max(runCount - 1, 1) * runSpacing
            context.evaluateScript(
                "const runCount = \(runCount), chartWidth = \(width), "
                    + "runPositions = '\(positions.map(String.init).joined(separator: " "))', "
                    + "pointsJSON = \(String(reflecting: pointsJSON));")
            context.evaluateScript(
                "const rowHeight = \(rowHeight), pagerHeight = \(pagerHeight); "
                    + "let chromeHeight = \(chromeHeight);")
            context.evaluateScript(
                #"""
                const Node = {TEXT_NODE: 3};
                const timers = new Map();
                let now = 0, lastTimer = 0;
                const setTimeout = (fn, delay) => {
                  timers.set(++lastTimer, {due: now + delay, fn});
                  return lastTimer;
                };
                const clearTimeout = timer => timers.delete(timer);
                const advance = milliseconds => {
                  now += milliseconds;
                  for (const [timer, {due, fn}] of timers) {
                    if (due <= now) { timers.delete(timer); fn(); }
                  }
                };
                const element = () => ({
                  events: {}, style: {}, dataset: {}, attributes: {}, children: [],
                  classList: { toggle(name, selected) { this[name] = selected } },
                  addEventListener(name, fn) { this.events[name] = fn },
                  fire(name, event) { this.events[name]?.(event) },
                  setAttribute(name, value) { this.attributes[name] = value },
                  append(...children) { this.children.push(...children); this.appended = children[children.length - 1] },
                  prepend(child) { this.prepended = child },
                  replaceChildren(...children) { this.children = children }
                });
                const makeLayer = () => {
                  const layer = element(), guide = element(), rail = element(), markers = element();
                  layer.hidden = true;
                  layer.guide = guide; layer.rail = rail; layer.markers = markers;
                  layer.querySelector = selector => selector === '.trend-guide' ? guide :
                    selector === '.trend-rail-active' ? rail : markers;
                  return layer;
                };
                const selectedLayer = makeLayer(), hoverLayer = makeLayer();
                const rows = Array.from({length: runCount}, (_, rank) => {
                  const row = element();
                  row.height = rowHeight;
                  row.getBoundingClientRect = () => ({height: row.hidden ? 0 : row.height});
                  const link = {textContent: `run-${rank}`, cloneNode() { return this }};
                  row.querySelector = selector => selector === '.commit a' ? link : {firstChild: {nodeType: Node.TEXT_NODE, textContent: ''}};
                  row.querySelectorAll = () => [];
                  return row;
                });
                const svg = {...element(), viewBox: {baseVal: {width: chartWidth, height: 172}},
                  querySelector: selector => selector === '.trend-selected-layer' ? selectedLayer :
                    selector === '.trend-hover-layer' ? hoverLayer : null,
                  querySelectorAll: () => [],
                  getBoundingClientRect: () => ({left: 0, width: chartWidth})};
                const plot = {...element(), dataset: {positions: runPositions, railTop: '162'},
                  querySelector: () => svg, key(key) { this.fire('keydown', {key, preventDefault() {}}) },
                  move(x, y = 0) { this.fire('pointermove', {clientX: x, clientY: y, pointerType: 'mouse'}) },
                  click(x) { this.fire('click', {clientX: x}) }};
                const readout = element(), pages = element(), newer = element(), older = element();
                const count = element();
                pages.querySelector = selector => selector.includes('newer') ? newer :
                  selector.includes('older') ? older : count;
                const pointsNode = {textContent: pointsJSON};
                const listeners = {};
                const addEventListener = (name, fn) => { listeners[name] = fn };
                const document = {
                  querySelector: selector => ({'.trend-data': plot, '.trend-points': pointsNode,
                    '.history-readout': readout, '.history-pagination': pages})[selector],
                  querySelectorAll: () => rows, createElement: element,
                  createElementNS: (_, tag) => ({...element(), tagName: tag}),
                  documentElement: {clientHeight: chromeHeight},
                  body: {getBoundingClientRect: () => ({height: rows.reduce(
                    (height, row) => height + row.getBoundingClientRect().height,
                    chromeHeight + (pages.hidden ? 0 : pagerHeight))})}
                };
                const resize = height => {
                  document.documentElement.clientHeight = height;
                  listeners.resize();
                };
                """#)
            context.evaluateScript(EmbeddedWebAssets.Scripts.historySelection)
            #expect(context.exception == nil)
            return context
        }
    }

    extension Site {
        @Suite struct HistoryPointerTests {
            private let newestPage = "1–10 of 11"
            private let oldestPage = "11–11 of 11"
            /// Matches the script's `restDelayMs`.
            private let restDelay = 200

            private func page(after actions: String) throws -> JSContext {
                let context = try FakeHistoryPage.load()
                context.evaluateScript(actions)
                #expect(context.exception == nil)
                return context
            }

            private func tablePage(_ context: JSContext) -> String {
                context.evaluateScript("count.textContent").toString()
            }

            private func readoutRun(_ context: JSContext) -> String {
                context.evaluateScript(
                    "readout.children.find(view => view.classList.match).children[0].textContent"
                ).toString()
            }

            @Test func aPassingPointerMovesTheReadoutButNotTheTablePage() throws {
                let step = restDelay - 1
                let context = try page(
                    after: """
                        plot.fire('pointerenter');
                        for (const x of [724, 484, 244, 4]) { plot.move(x); advance(\(step)); }
                        """)

                #expect(readoutRun(context) == "run-10")
                #expect(
                    context.evaluateScript("hoverLayer.guide.attributes.x1 === '4'").toBool())
                #expect(
                    context.evaluateScript("selectedLayer.guide.attributes.x1 === '804'").toBool())
                #expect(!context.evaluateScript("hoverLayer.hidden").toBool())
                #expect(!context.evaluateScript("selectedLayer.hidden").toBool())
                #expect(tablePage(context) == newestPage)
            }

            @Test func aRestingPointerTurnsTheTableToItsRun() throws {
                let context = try page(
                    after: "plot.fire('pointerenter'); plot.move(4); advance(\(restDelay))")

                #expect(tablePage(context) == oldestPage)
                #expect(context.evaluateScript("rows[10].classList.match").toBool())
            }

            @Test func anEngagedChartFollowsThePointerWithoutAnotherRest() throws {
                let context = try page(
                    after: """
                        plot.fire('pointerenter'); plot.move(4); advance(\(restDelay));
                        plot.move(804)
                        """)

                #expect(tablePage(context) == newestPage)
            }

            @Test func jitterWithinTheToleranceDoesNotPostponeTheRest() throws {
                let context = try page(
                    after: """
                        plot.fire('pointerenter'); plot.move(4, 10); advance(\(restDelay - 1));
                        plot.move(6, 12); advance(1)
                        """)

                #expect(tablePage(context) == oldestPage)
            }

            @Test func leavingBeforeRestingRestoresTheSelection() throws {
                let context = try page(
                    after: """
                        plot.fire('pointerenter'); plot.move(4); plot.fire('pointerleave');
                        advance(\(restDelay))
                        """)

                #expect(readoutRun(context) == "run-0")
                #expect(
                    context.evaluateScript("plot.attributes['aria-valuenow']").toString() == "11")
                #expect(tablePage(context) == newestPage)
            }

            @Test func leavingAnEngagedChartKeepsThePageAndTheSelection() throws {
                let context = try page(
                    after: """
                        plot.fire('pointerenter'); plot.move(4); advance(\(restDelay));
                        plot.fire('pointerleave')
                        """)

                #expect(readoutRun(context) == "run-10")
                #expect(tablePage(context) == oldestPage)
            }

            @Test func theNextVisitHasToRestAgain() throws {
                let context = try page(
                    after: """
                        plot.fire('pointerenter'); plot.move(4); advance(\(restDelay));
                        plot.fire('pointerleave'); plot.fire('pointerenter'); plot.move(804)
                        """)

                #expect(tablePage(context) == oldestPage)
            }

            @Test func aClickEngagesAtOnce() throws {
                let context = try page(
                    after: "plot.fire('pointerenter'); plot.click(4); plot.move(804)")

                #expect(tablePage(context) == newestPage)
            }

            @Test func arrowKeysStepFromThePointedRun() throws {
                let context = try page(
                    after: "plot.fire('pointerenter'); plot.move(84); plot.key('ArrowLeft')")

                #expect(readoutRun(context) == "run-10")
                #expect(tablePage(context) == oldestPage)
            }

            @Test func aChartFlagTurnsTheTableToItsRun() throws {
                let context = try page(after: "rows[10].fire('run-select')")

                #expect(tablePage(context) == oldestPage)
                #expect(readoutRun(context) == "run-10")
                #expect(context.evaluateScript("rows[10].classList.match").toBool())
            }

            private let enterNewestRow = "rows[0].fire('pointerenter', {pointerType: 'mouse'});"

            // Scrolling to the flagged row slides others under a pointer that has not moved.
            @Test func aRowSlidUnderAStillPointerDoesNotTakeAFlagsSelection() throws {
                let context = try page(after: "rows[10].fire('run-select'); \(enterNewestRow)")

                #expect(readoutRun(context) == "run-10")
            }

            @Test func rowsTakeTheSelectionAgainOnceThePointerMoves() throws {
                let context = try page(
                    after: """
                        rows[10].fire('run-select'); listeners.pointermove(); \(enterNewestRow)
                        """)

                #expect(readoutRun(context) == "run-0")
            }

            @Test func aTappedRowTakesTheSelectionFromAFlag() throws {
                let context = try page(
                    after: """
                        rows[10].fire('run-select');
                        rows[0].fire('pointerenter', {pointerType: 'touch'})
                        """)

                #expect(readoutRun(context) == "run-0")
            }

            @Test(arguments: ["plot.key('End')", "rows[0].fire('focusin')"])
            func aSelectionMadeElsewhereIsNotOverriddenByAPendingRest(action: String) throws {
                let context = try page(
                    after: """
                        plot.fire('pointerenter'); plot.move(4); \(action);
                        advance(\(restDelay))
                        """)

                #expect(readoutRun(context) == "run-0")
                #expect(tablePage(context) == newestPage)
            }

            @Test func hoverAndSelectedLayersRenderSolidDotsGapRingsAndLeadingGaps() throws {
                let points =
                    #"[{"measured":[false,true,false,true],"name":"lines","ys":[null,120,62,4]}]"#
                let context = try FakeHistoryPage.load(runCount: 4, pointsJSON: points)
                // Initially selected on run 3 (newest, measured at x=244, y=4).
                #expect(
                    context.evaluateScript(
                        "selectedLayer.markers.children[0].children[0].attributes.d === 'M244,4h0'"
                    ).toBool())
                #expect(
                    context.evaluateScript(
                        "selectedLayer.markers.children[0].children[1].hidden === true"
                    ).toBool())
                #expect(context.evaluateScript("hoverLayer.hidden === true").toBool())

                // Hover over interior bridged gap (index 2, x=164, interpolated y=62).
                context.evaluateScript("plot.fire('pointerenter'); plot.move(164);")
                #expect(context.evaluateScript("hoverLayer.hidden === false").toBool())
                #expect(
                    context.evaluateScript(
                        "hoverLayer.markers.children[0].children[0].classList['trend-marker-gap'] === true"
                    ).toBool())
                #expect(
                    context.evaluateScript(
                        "hoverLayer.markers.children[0].children[0].attributes.d === 'M164,62h0'"
                    ).toBool())
                #expect(
                    context.evaluateScript(
                        "hoverLayer.markers.children[0].children[1].hidden === false"
                    ).toBool())
                // Selected layer stays anchored on run 3.
                #expect(
                    context.evaluateScript("selectedLayer.guide.attributes.x1 === '244'").toBool())

                // Hover over leading gap (index 0, x=4, y=null): guide + rail show, marker hidden.
                context.evaluateScript("plot.move(4);")
                #expect(context.evaluateScript("hoverLayer.guide.attributes.x1 === '4'").toBool())
                #expect(
                    context.evaluateScript("hoverLayer.markers.children[0].hidden === true")
                        .toBool())

                // Leaving hides hover layer while preserving selected layer.
                context.evaluateScript("plot.fire('pointerleave');")
                #expect(context.evaluateScript("hoverLayer.hidden === true").toBool())
                #expect(context.evaluateScript("selectedLayer.hidden === false").toBool())
            }

            @Test func singleCommitHistoryHandlesPointerEventsWithoutErrors() throws {
                let points = #"[{"measured":[true],"name":"lines","ys":[80]}]"#
                let context = try FakeHistoryPage.load(runCount: 1, pointsJSON: points)
                context.evaluateScript("plot.fire('pointerenter'); plot.move(40); plot.click(40);")
                #expect(context.exception == nil)
                #expect(readoutRun(context) == "run-0")
            }

            @Test func activeRailTicksExtendDownwardFromRailTop() throws {
                let context = try page(after: "plot.fire('pointerenter'); plot.move(4);")
                #expect(
                    context.evaluateScript("selectedLayer.rail.attributes.y1 === '162'").toBool())
                #expect(
                    context.evaluateScript("selectedLayer.rail.attributes.y2 === '170'").toBool())
                #expect(
                    context.evaluateScript("hoverLayer.rail.attributes.y1 === '162'").toBool())
                #expect(
                    context.evaluateScript("hoverLayer.rail.attributes.y2 === '169'").toBool())
            }
        }
    }
#endif
