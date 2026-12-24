#if canImport(JavaScriptCore)
    import JavaScriptCore
    import Testing

    @testable import CovaneCore

    extension Coverage {
        @Suite struct SeriesRescalingScriptTests {
            /// A chart whose legend leaves only the line series on.
            private static let page = """
                const element = fields => Object.assign({ style: {}, attributes: {},
                  setAttribute(name, value) { this.attributes[name] = value; } }, fields);
                const series = element({}), end = element({ style: { top: '7.0px' } });
                const axis = element({});
                const scales = { textContent: JSON.stringify(
                  { lines: { transform: 'matrix(2)', values: ['90%'], ends: { lines: '42.0' } } }) };
                const events = {};
                const chart = {
                  querySelector: selector => selector === '.trend-scales' ? scales :
                    selector === '.trend-end[data-series="lines"]' ? end : series,
                  querySelectorAll: selector =>
                    selector === '.trend-value' ? [axis] :
                    selector === '[data-toggle]:checked' ? [{ dataset: { toggle: 'lines' } }] :
                    selector === 'g[data-series]' ? [series] : [],
                  addEventListener: (type, run) => events[type] = run
                };
                const document = { querySelector: () => chart };
                const addEventListener = () => {};
                """

            @Test func choosingSeriesMovesTheirNamesToTheRefittedAxis() throws {
                let context = try #require(JSContext())
                context.evaluateScript(Self.page)
                context.evaluateScript(SeriesRescaling.script)
                context.evaluateScript("events.change()")

                #expect(context.exception == nil)
                #expect(context.evaluateScript("end.style.top")?.toString() == "42.0px")
                #expect(
                    context.evaluateScript("series.attributes.transform")?.toString() == "matrix(2)"
                )
            }
        }
    }
#endif
