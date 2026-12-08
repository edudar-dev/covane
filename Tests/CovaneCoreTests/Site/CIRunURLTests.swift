import Testing

@testable import CovaneCore

extension Site {
    @Suite struct CIRunURLTests {
        @Test func infersGitHubActionsRunURLFromEnvironment() {
            let url = CIRunURL.resolve(environment: [
                "GITHUB_SERVER_URL": "https://github.com",
                "GITHUB_REPOSITORY": "edudar/covane",
                "GITHUB_RUN_ID": "987654321",
            ])
            #expect(url == "https://github.com/edudar/covane/actions/runs/987654321")
        }

        @Test func trimsTrailingSlashOnGitHubServerURL() {
            let url = CIRunURL.resolve(environment: [
                "GITHUB_SERVER_URL": "https://github.example.com/",
                "GITHUB_REPOSITORY": "org/repo",
                "GITHUB_RUN_ID": "42",
            ])
            #expect(url == "https://github.example.com/org/repo/actions/runs/42")
        }

        @Test func infersGitLabCIRunURLFromEnvironment() {
            let url = CIRunURL.resolve(environment: [
                "CI_JOB_URL": "https://gitlab.com/org/repo/-/jobs/12345"
            ])
            #expect(url == "https://gitlab.com/org/repo/-/jobs/12345")
        }

        @Test func explicitRunURLAlwaysWinsOverEnvironment() {
            let url = CIRunURL.resolve(
                explicit: "https://ci.example/explicit-run",
                environment: [
                    "GITHUB_SERVER_URL": "https://github.com",
                    "GITHUB_REPOSITORY": "edudar/covane",
                    "GITHUB_RUN_ID": "987654321",
                    "CI_JOB_URL": "https://gitlab.com/org/repo/-/jobs/12345",
                ]
            )
            #expect(url == "https://ci.example/explicit-run")
        }

        @Test func prefersGitHubActionsOverGitLabCIWhenBothPresent() {
            let url = CIRunURL.resolve(environment: [
                "GITHUB_SERVER_URL": "https://github.com",
                "GITHUB_REPOSITORY": "edudar/covane",
                "GITHUB_RUN_ID": "987654321",
                "CI_JOB_URL": "https://gitlab.com/org/repo/-/jobs/12345",
            ])
            #expect(url == "https://github.com/edudar/covane/actions/runs/987654321")
        }

        @Test(arguments: [
            ["GITHUB_SERVER_URL": "https://github.com", "GITHUB_REPOSITORY": "edudar/covane"],
            ["GITHUB_SERVER_URL": "https://github.com", "GITHUB_RUN_ID": "123"],
            ["GITHUB_REPOSITORY": "edudar/covane", "GITHUB_RUN_ID": "123"],
            [
                "GITHUB_SERVER_URL": "https://github.com",
                "GITHUB_REPOSITORY": "edudar/covane",
                "GITHUB_RUN_ID": "   ",
            ],
            [
                "GITHUB_SERVER_URL": "   ",
                "GITHUB_REPOSITORY": "edudar/covane",
                "GITHUB_RUN_ID": "123",
            ],
        ])
        func ignoresIncompleteGitHubActionsEnvironment(environment: [String: String]) {
            #expect(CIRunURL.resolve(environment: environment) == nil)
        }

        @Test(arguments: [
            "javascript:alert(1)",
            "file:///tmp/run",
            "not-a-url",
            "https://:80/foo",
            "   ",
            "",
        ])
        func ignoresInvalidCIJobURL(jobURL: String) {
            #expect(CIRunURL.resolve(environment: ["CI_JOB_URL": jobURL]) == nil)
        }

        @Test(arguments: [
            "javascript:alert(1)",
            "file:///tmp",
            "not-a-url",
            "https://",
            "/https://github.com/",
            "https://:80/foo",
        ])
        func ignoresInvalidGitHubServerURL(serverURL: String) {
            let url = CIRunURL.resolve(environment: [
                "GITHUB_SERVER_URL": serverURL,
                "GITHUB_REPOSITORY": "edudar/covane",
                "GITHUB_RUN_ID": "123",
            ])
            #expect(url == nil)
        }

        @Test func ignoresEmptyHostServerURLWhenRepositoryStartsWithSlash() {
            let url = CIRunURL.resolve(environment: [
                "GITHUB_SERVER_URL": "https://",
                "GITHUB_REPOSITORY": "/evil.com/repo",
                "GITHUB_RUN_ID": "123",
            ])
            #expect(url == nil)
        }

        @Test func fallsBackToGitLabWhenGitHubVariablesAreIncomplete() {
            let url = CIRunURL.resolve(environment: [
                "GITHUB_SERVER_URL": "https://github.com",
                "GITHUB_REPOSITORY": "edudar/covane",
                "CI_JOB_URL": "https://gitlab.com/org/repo/-/jobs/55",
            ])
            #expect(url == "https://gitlab.com/org/repo/-/jobs/55")
        }

        @Test func returnsNilForEmptyEnvironment() {
            #expect(CIRunURL.resolve(environment: [:]) == nil)
        }
    }
}
