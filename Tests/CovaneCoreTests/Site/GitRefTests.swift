import Testing

@testable import CovaneCore

extension Site {
    @Suite struct GitRefTests {
        @Test(arguments: [
            ("covane-data", "refs/heads/covane-data", "covane-data"),
            ("release/v1", "refs/heads/release/v1", "release/v1"),
            ("refs/heads/gh-pages", "refs/heads/gh-pages", "gh-pages"),
            ("refs/covane/pages", "refs/covane/pages", nil),
            ("refs/tags/v1.0.0", "refs/tags/v1.0.0", nil),
        ])
        func resolvesValidRefs(input: String, fullRef: String, branchName: String?) throws {
            let ref = try GitRef(input)
            #expect(ref.fullRef == fullRef)
            #expect(ref.branchName == branchName)
        }

        @Test func rejectsEmptyRef() {
            #expect(throws: GitRefError.empty) { try GitRef("  ") }
        }

        @Test(arguments: [
            "/leading", "trailing/", "a//b", "a..b", "has space", "refs/", "refs/covane/",
            "bad@{ref}", "branch.lock", "refs/heads/main.lock", ".leading-dot", "trailing-dot.",
            "a/.hidden/b", "ctrl\u{0001}char", "del\u{007F}char", "tilde~1", "caret^1", "colon:1",
            "q?mark", "star*1", "bracket[1", "back\\slash",
        ])
        func rejectsInvalidRefs(raw: String) {
            #expect(throws: GitRefError.invalid(raw)) { try GitRef(raw) }
        }
    }
}
