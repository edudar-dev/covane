import Foundation

/// Name and email used when committing published history to a Git ref.
public struct CommitAuthor: Sendable, Equatable {
    public let name: String
    public let email: String

    public init(name: String, email: String) {
        self.name = name
        self.email = email
    }

    /// Resolves the commit author using:
    /// 1. `GIT_AUTHOR_NAME` and `GIT_AUTHOR_EMAIL` from `environment` (when both non-empty)
    /// 2. Known CI provider defaults (`GITHUB_ACTIONS`, `GITLAB_CI`)
    /// 3. Local `git config` values (when both non-empty)
    /// 4. Fallback `Covane <covane@covane.edudar.dev>`
    public static func resolve(
        environment: [String: String] = [:],
        gitConfigName: String? = nil,
        gitConfigEmail: String? = nil
    ) -> CommitAuthor {
        if let name = nonEmpty(environment["GIT_AUTHOR_NAME"]),
            let email = nonEmpty(environment["GIT_AUTHOR_EMAIL"])
        {
            return CommitAuthor(name: name, email: email)
        }
        if environment["GITHUB_ACTIONS"] == "true" {
            return CommitAuthor(
                name: "github-actions[bot]",
                email: "41898282+github-actions[bot]@users.noreply.github.com")
        }
        if environment["GITLAB_CI"] == "true" {
            if let name = nonEmpty(environment["GITLAB_USER_NAME"]),
                let email = nonEmpty(environment["GITLAB_USER_EMAIL"])
            {
                return CommitAuthor(name: name, email: email)
            }
            return CommitAuthor(name: "GitLab CI", email: "gitlab-ci@noreply")
        }
        if let name = nonEmpty(gitConfigName), let email = nonEmpty(gitConfigEmail) {
            return CommitAuthor(name: name, email: email)
        }
        return CommitAuthor(name: "Covane", email: "covane@covane.edudar.dev")
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
            !trimmed.isEmpty
        else {
            return nil
        }
        return trimmed
    }
}
