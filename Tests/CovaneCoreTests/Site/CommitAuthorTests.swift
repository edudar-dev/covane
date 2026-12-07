import Testing

@testable import CovaneCore

extension Site {
    @Suite struct CommitAuthorTests {
        @Test func prefersGitAuthorEnvironmentVariablesOverCIAndGitConfig() {
            let author = CommitAuthor.resolve(
                environment: [
                    "GIT_AUTHOR_NAME": "Custom Bot",
                    "GIT_AUTHOR_EMAIL": "bot@example.com",
                    "GITHUB_ACTIONS": "true",
                ],
                gitConfigName: "Local User",
                gitConfigEmail: "local@example.com"
            )
            #expect(author == CommitAuthor(name: "Custom Bot", email: "bot@example.com"))
        }

        @Test func usesGitHubActionsBotWhenEnabled() {
            let author = CommitAuthor.resolve(
                environment: ["GITHUB_ACTIONS": "true"],
                gitConfigName: "Local User",
                gitConfigEmail: "local@example.com"
            )
            #expect(
                author
                    == CommitAuthor(
                        name: "github-actions[bot]",
                        email: "41898282+github-actions[bot]@users.noreply.github.com"))
        }

        @Test func usesGitLabUserOrFallbackWhenGitLabCIEnabled() {
            let withUser = CommitAuthor.resolve(environment: [
                "GITLAB_CI": "true",
                "GITLAB_USER_NAME": "Jane Doe",
                "GITLAB_USER_EMAIL": "jane@example.com",
            ])
            #expect(withUser == CommitAuthor(name: "Jane Doe", email: "jane@example.com"))

            let fallback = CommitAuthor.resolve(environment: ["GITLAB_CI": "true"])
            #expect(fallback == CommitAuthor(name: "GitLab CI", email: "gitlab-ci@noreply"))
        }

        @Test func fallsBackToGitConfigThenCovaneDefault() {
            let fromConfig = CommitAuthor.resolve(
                gitConfigName: "Local User", gitConfigEmail: "local@example.com")
            #expect(fromConfig == CommitAuthor(name: "Local User", email: "local@example.com"))

            let lastResort = CommitAuthor.resolve(
                environment: ["GIT_AUTHOR_NAME": "Only Name"],
                gitConfigName: "Only Name",
                gitConfigEmail: "   "
            )
            #expect(lastResort == CommitAuthor(name: "Covane", email: "covane@covane.edudar.dev"))
        }
    }
}
