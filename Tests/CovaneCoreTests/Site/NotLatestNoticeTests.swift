import Foundation
import Testing

@testable import CovaneCore

#if canImport(JavaScriptCore)
    import JavaScriptCore
#endif

extension Site {
    @Suite struct NotLatestNoticeTests {
        private let sampleFile = FileTotals(
            relativePath: "Core/Model.swift",
            lines: LineSummary(count: 10, covered: 9))
        private let expectedContainer =
            #"<p class="not-latest-notice" role="status" data-latest-url="../latest.json" data-history-url="../index.html" hidden></p>"#

        @Test func publishedIndexPageIncludesNoticeContainerAndScript() {
            let html = IndexPage(
                title: "Kit", files: [sampleFile], tests: nil, commit: "1111111",
                historyPath: "../index.html"
            ).html

            #expect(html.contains(expectedContainer))
            #expect(html.contains(EmbeddedWebAssets.Scripts.notLatestNotice))
        }

        @Test func standaloneIndexPageOmitsNoticeContainerAndScript() {
            let html = IndexPage(
                title: "Kit", files: [sampleFile], tests: nil, commit: "1111111", historyPath: nil
            ).html

            #expect(!html.contains("not-latest-notice"))
            #expect(!html.contains("data-latest-url"))
        }

        @Test func publishedTestsPageIncludesNoticeContainerAndScript() {
            let results = TestResults(cases: [
                TestResults.TestCase(
                    suite: "Suite", name: "testOne", seconds: 0.1, outcome: .passed)
            ])
            let html = TestsPage(
                title: "Kit", results: results,
                run: ReportHeader(commit: "1111111", historyPath: "../index.html")
            ).html

            #expect(html.contains(expectedContainer))
            #expect(html.contains(EmbeddedWebAssets.Scripts.notLatestNotice))
        }

        @Test func standaloneTestsPageOmitsNoticeContainerAndScript() {
            let results = TestResults(cases: [
                TestResults.TestCase(
                    suite: "Suite", name: "testOne", seconds: 0.1, outcome: .passed)
            ])
            let html = TestsPage(
                title: "Kit", results: results,
                run: ReportHeader(commit: "1111111", historyPath: nil)
            ).html

            #expect(!html.contains("not-latest-notice"))
            #expect(!html.contains("data-latest-url"))
        }

        #if canImport(JavaScriptCore)
            private func runNoticeScript(
                pathname: String, latestJSON: String?, ok: Bool = true
            ) throws -> JSContext {
                let context = try #require(JSContext())
                let jsonLiteral = latestJSON.map { String(reflecting: $0) } ?? "null"
                context.evaluateScript(
                    """
                    const el = tag => ({
                      tag, className: "", href: "", textContent: "", children: [],
                      append(...xs) { this.children.push(...xs); },
                      replaceChildren(...xs) { this.children = xs; }
                    });
                    const notice = {
                      ...el("p"), hidden: true,
                      dataset: { latestUrl: "../latest.json", historyUrl: "../index.html" }
                    };
                    const location = { pathname: \(String(reflecting: pathname)) };
                    const document = {
                      querySelector: s => s === ".not-latest-notice" ? notice : null,
                      createElement: el
                    };
                    let fetchedUrl = null, fetchedOptions = null;
                    const fetch = (url, options) => {
                      fetchedUrl = url; fetchedOptions = options;
                      const payload = \(jsonLiteral);
                      const rejected = { then() { return rejected; }, catch(f) { f(new Error()); return rejected; } };
                      if (payload === null) return rejected;
                      return {
                        then(onRes) {
                          const res = {
                            ok: \(ok ? "true" : "false"),
                            json: () => ({ then(f) { f(JSON.parse(payload)); return { catch() {} }; } })
                          };
                          const next = onRes(res);
                          return next && next.then ? next : { then() { return { catch() {} }; }, catch() {} };
                        }
                      };
                    };
                    """)
                context.evaluateScript(EmbeddedWebAssets.Scripts.notLatestNotice)
                #expect(context.exception == nil)
                return context
            }

            @Test func scriptShowsNoticeWhenNewerCommitIsUnavailable() throws {
                let context = try runNoticeScript(
                    pathname: "/covane/tests/1111111/index.html",
                    latestJSON:
                        #"{"commit":"2222222","folder":"2222222","unavailable":"The package tests did not run"}"#
                )

                #expect(context.evaluateScript("fetchedUrl").toString() == "../latest.json")
                #expect(context.evaluateScript("fetchedOptions.cache").toString() == "no-cache")
                #expect(context.evaluateScript("notice.hidden").toBool() == false)
                #expect(
                    context.evaluateScript("notice.children[0].textContent").toString()
                        == "Not the latest commit.")
                #expect(
                    context.evaluateScript("notice.children[1].textContent").toString()
                        == "Latest commit 2222222 has no coverage data (The package tests did not run)."
                )
                #expect(
                    context.evaluateScript("notice.children[2].children[0].href").toString()
                        == "../2222222/index.html")
                #expect(
                    context.evaluateScript("notice.children[2].children[1].href").toString()
                        == "../index.html")
            }

            @Test func scriptShowsNoticeWhenViewingOlderCommitAndLatestHasCoverage() throws {
                let context = try runNoticeScript(
                    pathname: "/tests/1111111/tests.html",
                    latestJSON: #"{"commit":"2222222","folder":"2222222"}"#
                )

                #expect(context.evaluateScript("notice.hidden").toBool() == false)
                #expect(
                    context.evaluateScript("notice.children[1].textContent").toString()
                        == "Viewing an earlier commit; latest is 2222222.")
                #expect(
                    context.evaluateScript("notice.children[2].children[0].href").toString()
                        == "../2222222/index.html")
            }

            @Test(arguments: [
                "/covane/tests/2222222/index.html",
                "/covane/tests/2222222/tests.html",
                "/covane/tests/2222222/",
            ])
            func scriptHidesNoticeWhenAlreadyOnLatestCommit(pathname: String) throws {
                let context = try runNoticeScript(
                    pathname: pathname, latestJSON: #"{"commit":"2222222","folder":"2222222"}"#)

                #expect(context.evaluateScript("notice.hidden").toBool() == true)
            }

            @Test func scriptHandlesEncodedFolderNamesAndIgnoresUnsafeFolders() throws {
                let matching = try runNoticeScript(
                    pathname: "/tests/pr%207%23a/index.html", latestJSON: #"{"folder":"pr 7#a"}"#)
                #expect(matching.evaluateScript("notice.hidden").toBool() == true)

                let unsafe = try runNoticeScript(
                    pathname: "/tests/1111111/index.html", latestJSON: #"{"folder":"../evil"}"#)
                #expect(unsafe.evaluateScript("notice.hidden").toBool() == true)
            }

            @Test func scriptStaysHiddenWhenFetchFailsOrReturnsNotFound() throws {
                let networkError = try runNoticeScript(
                    pathname: "/tests/1111111/index.html", latestJSON: nil)
                #expect(networkError.evaluateScript("notice.hidden").toBool() == true)

                let notFound = try runNoticeScript(
                    pathname: "/tests/1111111/index.html",
                    latestJSON: #"{"folder":"2222222"}"#, ok: false)
                #expect(notFound.evaluateScript("notice.hidden").toBool() == true)
            }
        #endif
    }
}
