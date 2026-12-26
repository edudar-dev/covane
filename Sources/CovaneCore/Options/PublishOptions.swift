import Foundation

/// What `covane publish` was asked to do, read from the arguments after the command word.
public struct PublishOptions: Sendable, Equatable {
    public static let commandWord = "publish"

    public static let usage = """
        usage: covane publish [--bundle <bundle folder>] [--site <report folder>]
                              [--pages-ref <name|ref> | --pages-branch <name|ref>]
                              [--output <folder|url>] [--remote <name>] [--title <text>]
                              [--commit <sha>] [--subject <text>]
                              [--run-url <https-url>] [--junit <[label=]file|folder>]...
                              [--test-timing <file.json>]...
                              [--tests-outcome success|failure|skipped|cancelled]
                              [--report-outcome success|failure|skipped|cancelled]
                              [--runs-to-keep <n>]
        \(ReportAppearance.usage)
        """

    public static let defaultRemote = "origin"

    /// A report bundle directory holding `site/`, `meta.json`, and optional `junit/` or
    /// timing files; nil when options are passed directly.
    public let bundleFolder: String?
    /// The report folder to publish; unused, and so need not exist, when an outcome says
    /// the run has no coverage.
    public let siteFolder: String
    /// The Git ref to publish to; nil when publishing only to `outputDestination`.
    public let pagesRef: GitRef?
    /// A local folder or cloud object-storage destination to publish to; nil when
    /// publishing only to `pagesRef`.
    public let outputDestination: PublishDestination?
    /// The Git remote to push `pagesRef` to; defaults to `"origin"`.
    public let remote: String
    public let title: String
    /// Nil to take the repository's current commit.
    public let commit: String?
    /// Nil to take the current commit's subject.
    public let subject: String?
    public let runURL: String?
    public let junitInputs: [JUnitInput]
    /// Runner-measured elapsed interval files in JSON; empty when none were supplied.
    public let testTimingPaths: [String]
    public let testsOutcome: ActionOutcome
    public let reportOutcome: ActionOutcome
    public let runsToKeep: Int

    private let explicitFlags: ExplicitFlags

    private struct ExplicitFlags: Sendable, Equatable {
        let target: Bool
        let remote: Bool
        let title: Bool
        let testsOutcome: Bool
        let reportOutcome: Bool
    }

    /// - Throws: `ReportOptionsError`, `GitRefError`, or `PublishDestinationError` for an
    ///   unknown option, an option without its value, a missing or conflicting target, an
    ///   invalid ref or destination, an outcome that isn't one of the four, or a run count
    ///   that isn't a whole number of at least one.
    public init(arguments: [String]) throws {
        let values = try OptionValues(arguments: arguments, allowed: Self.options)
        bundleFolder = values["--bundle"]
        if let bundleFolder {
            siteFolder =
                values["--site"]
                ?? URL(fileURLWithPath: bundleFolder, isDirectory: true)
                .appendingPathComponent("site").path
        } else {
            siteFolder = try values.required("--site")
        }
        let pagesBranch = values["--pages-branch"]
        let pagesRefValue = values["--pages-ref"]
        guard pagesBranch == nil || pagesRefValue == nil else {
            throw ReportOptionsError.pagesBranchWithPagesRef
        }
        pagesRef = try (pagesRefValue ?? pagesBranch).map(GitRef.init)
        outputDestination = try values["--output"].map(PublishDestination.init(parsing:))
        if bundleFolder == nil {
            if values["--remote"] != nil, pagesRef == nil {
                throw ReportOptionsError.remoteWithoutPagesRef
            }
            guard pagesRef != nil || outputDestination != nil else {
                throw ReportOptionsError.missingPublishTarget
            }
        }
        remote = values["--remote"] ?? Self.defaultRemote
        title = values["--title"] ?? ReportOptions.defaultTitle
        commit = values["--commit"]
        subject = values["--subject"]
        runURL = try values.runURL()
        testTimingPaths = values.all("--test-timing")
        junitInputs = try values.all("--junit").map(JUnitInput.init)
        testsOutcome = try Self.outcome(values, "--tests-outcome")
        reportOutcome = try Self.outcome(values, "--report-outcome")
        runsToKeep = try Self.runsToKeep(values)
        explicitFlags = ExplicitFlags(
            target: pagesRef != nil || outputDestination != nil,
            remote: values["--remote"] != nil,
            title: values["--title"] != nil,
            testsOutcome: values["--tests-outcome"] != nil,
            reportOutcome: values["--report-outcome"] != nil
        )
    }

    private init(
        bundleFolder: String?,
        siteFolder: String,
        pagesRef: GitRef?,
        outputDestination: PublishDestination?,
        remote: String,
        title: String,
        commit: String?,
        subject: String?,
        runURL: String?,
        junitInputs: [JUnitInput],
        testTimingPaths: [String],
        testsOutcome: ActionOutcome,
        reportOutcome: ActionOutcome,
        runsToKeep: Int,
        explicitFlags: ExplicitFlags
    ) {
        self.bundleFolder = bundleFolder
        self.siteFolder = siteFolder
        self.pagesRef = pagesRef
        self.outputDestination = outputDestination
        self.remote = remote
        self.title = title
        self.commit = commit
        self.subject = subject
        self.runURL = runURL
        self.junitInputs = junitInputs
        self.testTimingPaths = testTimingPaths
        self.testsOutcome = testsOutcome
        self.reportOutcome = reportOutcome
        self.runsToKeep = runsToKeep
        self.explicitFlags = explicitFlags
    }

    /// Merges `meta.json` defaults from a `--bundle` directory, letting explicit CLI flags
    /// take precedence.
    /// - Throws: `ReportOptionsError`, `GitRefError`, `PublishDestinationError`, or
    ///   `PublishBundleMetadataError`.
    public func resolved(
        with metadata: PublishBundleMetadata?,
        fileExists: (String) -> Bool
    ) throws -> PublishOptions {
        guard let bundleFolder else { return self }
        let bundleURL = URL(fileURLWithPath: bundleFolder, isDirectory: true)
        let (effectivePagesRef, effectiveOutput) = try resolveTarget(with: metadata)
        let effectiveRemote = try resolveRemote(with: metadata, pagesRef: effectivePagesRef)
        let effectiveTitle =
            explicitFlags.title ? title : (metadata?.title?.nonEmpty ?? ReportOptions.defaultTitle)
        let effectiveTestsOutcome = try resolveOutcome(
            explicit: explicitFlags.testsOutcome ? testsOutcome : nil,
            metadataValue: metadata?.testsOutcome,
            field: "testsOutcome")
        let effectiveReportOutcome = try resolveOutcome(
            explicit: explicitFlags.reportOutcome ? reportOutcome : nil,
            metadataValue: metadata?.reportOutcome,
            field: "reportOutcome")
        let effectiveJUnit = try resolveJUnitInputs(
            with: metadata, bundleURL: bundleURL, fileExists: fileExists)
        let effectiveTiming = try resolveTimingPaths(
            with: metadata, bundleURL: bundleURL, fileExists: fileExists)

        return PublishOptions(
            bundleFolder: bundleFolder,
            siteFolder: siteFolder,
            pagesRef: effectivePagesRef,
            outputDestination: effectiveOutput,
            remote: effectiveRemote,
            title: effectiveTitle,
            commit: commit,
            subject: subject,
            runURL: runURL,
            junitInputs: effectiveJUnit,
            testTimingPaths: effectiveTiming,
            testsOutcome: effectiveTestsOutcome,
            reportOutcome: effectiveReportOutcome,
            runsToKeep: runsToKeep,
            explicitFlags: explicitFlags)
    }

    private func resolveTarget(
        with metadata: PublishBundleMetadata?
    ) throws -> (GitRef?, PublishDestination?) {
        let effectivePagesRef: GitRef?
        let effectiveOutput: PublishDestination?
        if explicitFlags.target {
            effectivePagesRef = pagesRef
            effectiveOutput = outputDestination
        } else {
            effectivePagesRef = try metadata?.pagesRef?.nonEmpty.map { raw in
                do {
                    return try GitRef(raw)
                } catch {
                    throw PublishBundleMetadataError.invalidField(
                        field: "pagesRef", message: "\(error)")
                }
            }
            effectiveOutput = try metadata?.published?.nonEmpty.map { raw in
                do {
                    return try PublishDestination(parsing: raw)
                } catch {
                    throw PublishBundleMetadataError.invalidField(
                        field: "published", message: "\(error)")
                }
            }
        }
        guard effectivePagesRef != nil || effectiveOutput != nil else {
            throw ReportOptionsError.missingPublishTarget
        }
        return (effectivePagesRef, effectiveOutput)
    }

    private func resolveRemote(
        with metadata: PublishBundleMetadata?,
        pagesRef: GitRef?
    ) throws -> String {
        if explicitFlags.remote {
            guard pagesRef != nil else {
                throw ReportOptionsError.remoteWithoutPagesRef
            }
            return remote
        }
        guard pagesRef != nil else { return Self.defaultRemote }
        return metadata?.remote?.nonEmpty ?? Self.defaultRemote
    }

    private func resolveOutcome(
        explicit: ActionOutcome?,
        metadataValue: String?,
        field: String
    ) throws -> ActionOutcome {
        if let explicit { return explicit }
        guard let raw = metadataValue?.nonEmpty else { return .skipped }
        guard let parsed = ActionOutcome(rawValue: raw) else {
            throw PublishBundleMetadataError.invalidOutcome(field: field, value: raw)
        }
        return parsed
    }

    private func resolveJUnitInputs(
        with metadata: PublishBundleMetadata?,
        bundleURL: URL,
        fileExists: (String) -> Bool
    ) throws -> [JUnitInput] {
        guard junitInputs.isEmpty else { return junitInputs }
        return try (metadata?.junit ?? []).compactMap { entry in
            guard let relativePath = entry.path.nonEmpty else { return nil }
            let fullPath = try resolveBundleRelativePath(
                relativePath, field: "junit", bundleURL: bundleURL)
            guard fileExists(fullPath) else { return nil }
            return JUnitInput(label: entry.label?.nonEmpty, path: fullPath)
        }
    }

    private func resolveTimingPaths(
        with metadata: PublishBundleMetadata?,
        bundleURL: URL,
        fileExists: (String) -> Bool
    ) throws -> [String] {
        guard testTimingPaths.isEmpty else { return testTimingPaths }
        guard let relativePath = metadata?.timing?.nonEmpty else { return [] }
        let fullPath = try resolveBundleRelativePath(
            relativePath, field: "timing", bundleURL: bundleURL)
        return fileExists(fullPath) ? [fullPath] : []
    }

    private func resolveBundleRelativePath(
        _ relativePath: String,
        field: String,
        bundleURL: URL
    ) throws -> String {
        let chars = Array(relativePath)
        let hasDrivePrefix = chars.count >= 2 && chars[0].isLetter && chars[1] == ":"
        if relativePath.hasPrefix("/") || relativePath.hasPrefix("\\") || hasDrivePrefix {
            throw PublishBundleMetadataError.pathOutsideBundle(field: field, path: relativePath)
        }
        let bundleBase = bundleURL.standardizedFileURL
        let bundlePrefix =
            bundleBase.path == "/"
            ? "/"
            : (bundleBase.path.hasSuffix("/") ? bundleBase.path : bundleBase.path + "/")
        let resolved = bundleBase.appendingPathComponent(relativePath).standardizedFileURL
        guard resolved.path == bundleBase.path || resolved.path.hasPrefix(bundlePrefix) else {
            throw PublishBundleMetadataError.pathOutsideBundle(field: field, path: relativePath)
        }
        return resolved.path
    }

    private static let options: Set = [
        "--bundle", "--test-timing",
        "--run-url", "--junit", "--site", "--pages-branch", "--pages-ref", "--output", "--remote",
        "--title", "--commit", "--subject", "--tests-outcome", "--report-outcome",
        "--runs-to-keep",
    ]

    private static func outcome(_ values: OptionValues, _ option: String) throws -> ActionOutcome {
        guard let value = values[option] else { return .success }
        guard let outcome = ActionOutcome(rawValue: value) else {
            throw ReportOptionsError.notAnOutcome(option: option, value: value)
        }
        return outcome
    }

    private static func runsToKeep(_ values: OptionValues) throws -> Int {
        let option = "--runs-to-keep"
        guard let value = values[option] else { return PublishedLayout.defaultRunsToKeep }
        guard let count = Int(value), count >= 1 else {
            throw ReportOptionsError.notPositive(option: option, value: value)
        }
        return count
    }
}
