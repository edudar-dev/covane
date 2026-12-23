import Testing

@testable import CovaneCore

@Suite struct UnavailableJobSummaryTests {
    private static let checkout = "/home/runner/work/kit/kit"

    private func markdown(
        reason: String = "No export.", tests: TestCounts? = nil,
        testGroups: [RunTotals.TestGroup] = [], commit: String? = nil
    ) -> String {
        UnavailableJobSummary(
            reason: reason, tests: tests, testGroups: testGroups, commit: commit,
            checkoutFolders: [Self.checkout]
        ).markdown
    }

    @Test func saysThatCoverageIsUnavailableAndWhy() {
        #expect(
            markdown(commit: "abc1234")
                == "### Coverage at abc1234\n\n**Coverage unavailable:** No export.\n")
    }

    @Test func showsTestAndGroupCounts() {
        let counts = TestCounts(total: 3, failed: 1, skipped: 0)
        let group = RunTotals.TestGroup(label: "unit", counts: counts)

        let text = markdown(tests: counts, testGroups: [group])

        #expect(text.contains("**3 tests**: 2 passed, 1 failed, 0 skipped."))
        #expect(text.contains("- unit: 2 passed, 1 failed, 0 skipped"))
    }

    @Test func leavesTheCheckoutFolderOutOfPaths() {
        let text = markdown(reason: "No profile at \(Self.checkout)/.build/default.profdata.")

        #expect(text.contains("No profile at .build/default.profdata."))
        #expect(!text.contains(Self.checkout))
    }

    @Test func namesTheCheckoutFolderItselfAsADot() {
        #expect(markdown(reason: "Nothing inside \(Self.checkout).").contains("Nothing inside .."))
    }

    /// macOS names a folder both with and without `/private`, one inside the other.
    @Test func leavesOutWhicheverNameOfTheCheckoutFolderAPathUses() {
        let text = UnavailableJobSummary(
            reason: "/private/tmp/kit/a and /tmp/kit/b", tests: nil, commit: nil,
            checkoutFolders: ["/tmp/kit", "/private/tmp/kit"]
        ).markdown

        #expect(text.contains(" a and b\n"))
    }

    @Test func keepsPathsWhenTheCommandRanAtTheRoot() {
        let text = UnavailableJobSummary(
            reason: "No export at build/coverage.json or /tmp/a.", tests: nil, commit: nil,
            checkoutFolders: ["/"]
        ).markdown

        #expect(text.contains(" No export at build/coverage.json or /tmp/a.\n"))
    }

    @Test func keepsASiblingFolderThatSharesTheCheckoutName() {
        let reason = "\(Self.checkout)-cache and \(Self.checkout).old/a"

        #expect(markdown(reason: reason).contains(reason))
    }

    @Test func keepsAReasonOnOneLineWithoutHTML() {
        let text = markdown(reason: "`swift test` failed: <root>\n\n  error: no module")

        #expect(text.contains("`swift test` failed: &lt;root> error: no module\n"))
    }

    @Test func redactsSecrets() {
        let text = markdown(reason: "fetch https://user:secretpass@host failed")

        #expect(!text.contains("secretpass"))
    }
}
