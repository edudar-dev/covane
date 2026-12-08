import Foundation

/// Resolves a CI run URL from CI environment variables when `--run-url` is omitted.
public enum CIRunURL {
    /// Returns `explicitRunURL` when provided; otherwise infers a web run URL from
    /// `environment` (GitHub Actions or GitLab CI), returning `nil` when variables are
    /// missing, incomplete, or not a valid `http`/`https` URL.
    public static func resolve(
        explicit explicitRunURL: String? = nil,
        environment: [String: String] = [:]
    ) -> String? {
        if let explicitRunURL {
            return explicitRunURL
        }
        if let githubURL = gitHubActionsURL(from: environment) {
            return githubURL
        }
        if let gitlabURL = gitLabCIURL(from: environment) {
            return gitlabURL
        }
        return nil
    }

    static func validatedWebURL(_ value: String) -> String? {
        guard let url = URL(string: value),
            let scheme = url.scheme?.lowercased(),
            scheme == "https" || scheme == "http",
            let host = url.host,
            !host.isEmpty
        else { return nil }
        return value
    }

    private static func gitHubActionsURL(from environment: [String: String]) -> String? {
        guard let rawServer = nonEmpty(environment["GITHUB_SERVER_URL"]),
            var serverURL = validatedWebURL(rawServer),
            let repository = nonEmpty(environment["GITHUB_REPOSITORY"]),
            let runID = nonEmpty(environment["GITHUB_RUN_ID"])
        else { return nil }
        while serverURL.hasSuffix("/") {
            serverURL.removeLast()
        }
        let candidate = "\(serverURL)/\(repository)/actions/runs/\(runID)"
        return validatedWebURL(candidate)
    }

    private static func gitLabCIURL(from environment: [String: String]) -> String? {
        guard let jobURL = nonEmpty(environment["CI_JOB_URL"]) else { return nil }
        return validatedWebURL(jobURL)
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
            !trimmed.isEmpty
        else { return nil }
        return trimmed
    }
}
