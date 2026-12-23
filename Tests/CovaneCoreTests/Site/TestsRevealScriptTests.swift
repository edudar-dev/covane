#if canImport(JavaScriptCore)
    import JavaScriptCore
    import Testing

    @testable import CovaneCore

    extension Site {
        @Suite struct TestsRevealScriptTests {
            /// A row two folders deep, with a link to it, on a page whose filters and group
            /// selection can hide it.
            private static let page = """
                let filtered = false, otherGroup = false, focused = false, scrolled = false;
                const outer = { open: false, parentElement: { closest: () => null } };
                const inner = { open: false, parentElement: { closest: () => outer } };
                const row = {
                  closest: selector =>
                    selector === 'details' ? inner : filtered || otherGroup ? {} : null,
                  focus: () => focused = true,
                  scrollIntoView: () => scrolled = true
                };
                const search = { value: 'typed', dispatchEvent: () => filtered = false };
                const failedOnly = { checked: true };
                const all = { click: () => otherGroup = false };
                const link = { hash: '#test-3', addEventListener: (type, run) => link[type] = run };
                const controls = {
                  '#test-search': search, '#failed-only': failedOnly, '[data-group-filter="all"]': all
                };
                const document = {
                  getElementById: id => id === 'test-3' ? row : null,
                  querySelector: selector => controls[selector],
                  querySelectorAll: () => [link]
                };
                const location = { hash: '' };
                const events = {};
                const addEventListener = (type, run) => events[type] = run;
                class Event {}
                """

            /// Loads the script at `hash`, then runs `steps`.
            private func run(
                at hash: String = "", after setup: String = "", then steps: String = ""
            ) throws -> JSContext {
                let context = try #require(JSContext())
                context.evaluateScript(Self.page)
                context.evaluateScript("location.hash = '\(hash)'; \(setup)")
                context.evaluateScript(EmbeddedWebAssets.Scripts.testsReveal)
                context.evaluateScript(steps)
                #expect(context.exception == nil)
                return context
            }

            private func holds(_ expression: String, in context: JSContext) -> Bool {
                context.evaluateScript(expression)?.toBool() == true
            }

            private let reached = "inner.open && outer.open && focused && scrolled"

            @Test func anAddressNamingARowOpensItsFoldersAndReachesIt() throws {
                let context = try run(at: "#test-3")

                #expect(holds(reached, in: context))
            }

            @Test func followingALinkReachesTheRow() throws {
                let context = try run(then: "location.hash = '#test-3'; events.hashchange()")

                #expect(holds(reached, in: context))
            }

            @Test func followingTheSameLinkAgainReopensTheFolders() throws {
                let context = try run(
                    at: "#test-3", then: "inner.open = outer.open = false; link.click()")

                #expect(holds("inner.open && outer.open", in: context))
            }

            @Test func filtersHidingTheRowAreCleared() throws {
                let context = try run(at: "#test-3", after: "filtered = true")

                #expect(holds("search.value === '' && !failedOnly.checked", in: context))
            }

            @Test func filtersShowingTheRowStay() throws {
                let context = try run(at: "#test-3")

                #expect(holds("search.value === 'typed' && failedOnly.checked", in: context))
            }

            @Test func anotherSelectedGroupGivesWayToAllGroups() throws {
                let context = try run(at: "#test-3", after: "otherGroup = true")

                #expect(holds("!otherGroup", in: context))
            }

            @Test func otherAddressesAreLeftAlone() throws {
                let context = try run(at: "#failure-1")

                #expect(holds("!inner.open && !focused && !scrolled", in: context))
            }
        }
    }
#endif
