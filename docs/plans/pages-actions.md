# Plan: GitHub Pages via GitHub Actions and universal publishing

Status: reviewed and ready to implement (tracked in issues #36-#43).

Priority: **P2**, because GitHub Pages now defaults to deploying with GitHub Actions;
requiring the "Classic" branch-based source adds manual setup for every new repository.
Supporting local directories, hidden Git refs, non-Git run IDs, and cloud storage URLs
(AWS S3, Cloudflare R2, GCP Cloud Storage, Azure Blob Storage) across `covane` and
`covane publish` makes Covane platform-agnostic across GitHub Actions, other Git hosts
(GitLab, Codeberg/Forgejo, self-hosted Git), and non-Git workflows on macOS, Linux, and
Windows.

## Context

- Today `gh-pages` serves two roles in Covane ([DESIGN.md](../DESIGN.md) D6, D9):
  1. **Persistent history store:** keeps up to `--runs-to-keep` (default 100) commit
     folders (`tests/<commit>/`), `tests/index.html`, the root redirect `index.html`, and
     each run's `totals.json`. `covane --pages-branch` reads `totals.json` from the branch
     for baselines and sparklines (including on pull requests with `contents: read`).
  2. **Deployment trigger:** pushing to `gh-pages` triggers Classic GitHub Pages.
- `actions/upload-pages-artifact` + `actions/deploy-pages` replaces the entire site on
  every run and provides no built-in storage for earlier runs. Actions caches evict after
  7 days of inactivity and workflow artifacts expire (at most 90 days), so neither can
  safely replace a persistent store for history.
- Covane's generated site already uses relative paths only (D3), and `Publisher.stage(in:)`
  already assembles the entire site on a plain filesystem directory without calling `git`.
- Covane has no dependencies beyond Foundation (D1), runs on macOS, Linux, and Windows,
  and invokes external CLIs (`git`, `swift`, `llvm-cov`) via `runProgram`. Using the
  official cloud CLIs (`aws`, `gcloud`, `az`) preserves zero dependencies and inherits
  each provider's native CI authentication (OIDC Workload Identity / federated
  credentials, IAM roles, profiles, SAS tokens, and S3-compatible endpoints via
  `AWS_ENDPOINT_URL`).

## Decisions

1. **Scope of cloud `--output`:** only `covane publish --output` accepts cloud storage
   URLs. `covane --output` and `covane unavailable --output` stay strictly local, keeping
   report generation free of network writes and credentials (D1).
2. **Universal destination parsing (`PublishDestination` in `CovaneCore`):**
   - Local directory: any path without `"://"` (keeps Windows drive paths like
     `C:\build\pages`, `C:/build/pages`, and UNC paths `\\server\share` as `.directory`).
   - **AWS S3 and S3-compatible stores:**
     - Shorthand: `s3://<bucket>[/<prefix>]` (works with any S3-compatible endpoint via
       `AWS_ENDPOINT_URL`).
     - Official AWS HTTPS: `https://<bucket>.s3[.<region>].amazonaws.com[/<prefix>]` and
       path-style `https://s3[.<region>].amazonaws.com/<bucket>[/<prefix>]`.
     - Cloudflare R2 HTTPS: `https://<account>.r2.cloudflarestorage.com/<bucket>[/<prefix>]`
       (parsed as S3 with `endpointURL` set automatically for `aws --endpoint-url`).
   - **GCP Cloud Storage:**
     - Shorthand: `gs://<bucket>[/<prefix>]`.
     - Official HTTPS: `https://storage.googleapis.com/<bucket>[/<prefix>]`.
   - **Azure Blob Storage (public and sovereign clouds):**
     - Shorthand: `wasbs://<container>@<account>.blob.core.<suffix>[/<prefix>]`
       (e.g. `blob.core.windows.net`, `blob.core.usgovcloudapi.net`,
       `blob.core.chinacloudapi.cn`).
     - Official HTTPS: `https://<account>.blob.core.<suffix>/<container>[/<prefix>]`.
   - Trailing slashes are normalized away. Missing bucket/container, unsupported schemes
     (`http://`, `ftp://`), or unrecognized `https://` hosts exit 64 rather than being
     treated as local directories.
3. **`covane publish --output <folder|url>` and optional `--pages-branch` / `--pages-ref`:**
   - At least one of `--pages-branch` / `--pages-ref` or `--output` is required (missing
     all exits 64).
   - Overlapping `--site` and local `--output` paths (equal or either containing the other)
     are refused so exporting `--output` can never wipe `--site`.
   - **Branch/ref only:** identical to today (Classic GitHub Pages or branch-watched host).
   - **Branch/ref + `--output`:** fetches, stages, commits and pushes the branch/ref as
     today, then exports/mirrors the final assembled tree (excluding `.git`) to `--output`.
     When the branch/ref is unchanged, `--output` is still written/synced (keeps
     `actions/upload-pages-artifact` working and self-heals cloud buckets if a prior run
     failed after pushing).
   - **`--output` only (no Git branch/ref):**
     - Local directory: stages directly into `<folder>` in place (reads `<folder>/tests/`,
       adds `tests/<commit>/`, prunes, rebuilds `tests/index.html` and root `index.html`).
     - Cloud storage URL: the bucket/container is the history store. Downloads **only**
       `tests/*/totals.json` into a temp folder, stages the new run + `tests/index.html` +
       `tests/report.css` + root `index.html`, uploads in safe order (`tests/<commit>/`
       first with deletion scoped strictly to `tests/<commit>/` so overwriting a commit
       removes stale `coverage/*.html` files, then entry/history pages, then deletes pruned
       `tests/<old-commit>/` prefixes). Leaves `Cache-Control` unset (defers to bucket/CDN
       defaults). Omits `.nojekyll` on cloud uploads (keeps `.nojekyll` on Git branches and
       local outputs).
4. **Non-Git run identity (`--commit` and `--subject`):**
   - Relax `PublishedLayout.runFolder(forCommit:)` to accept any safe single path segment
     (`[A-Za-z0-9._-]`, non-empty, not starting with `.`, not `.` or `..`), so SVN
     revisions, Perforce changelists, Jujutsu IDs, build numbers and tags work. Full-length
     hex SHAs (40 or 64 hex digits) are still shortened to 7 characters.
   - In `covane publish`, when `--commit` is provided and `--subject` is omitted outside a
     Git repository, fall back to an empty subject with a stderr note (matching
     `ReportedCommit` in `covane`) instead of failing.
5. **Non-branch Git refs, `--pages-ref` alias, `--remote`, and commit author fallback:**
   - Both `covane` and `covane publish` accept `--pages-ref <name|ref>` as an alias for
     `--pages-branch <name|ref>` (passing both exits 64), and `--remote <name>` (default
     `origin`; rejected with exit 64 when neither `--pages-branch` nor `--pages-ref` is
     set).
   - Values starting with `refs/` (such as `refs/covane/pages`) are used as full Git refs;
     bare names resolve to `refs/heads/<name>`. `ls-remote` drops `--heads` so it works for
     both branches and custom refs.
   - Git commit author precedence (resolved in `CovaneCore` without I/O):
     1. Standard Git env vars (`GIT_AUTHOR_NAME` and `GIT_AUTHOR_EMAIL`).
     2. Known CI provider defaults: GitHub Actions (`GITHUB_ACTIONS=true` ->
        `github-actions[bot] <41898282+github-actions[bot]@users.noreply.github.com>`),
        GitLab CI (`GITLAB_CI=true` -> `GITLAB_USER_NAME` / `GITLAB_USER_EMAIL` or
        `GitLab CI <gitlab-ci@noreply>`).
     3. Existing local `git config user.name` and `user.email` when set.
     4. Last resort: `Covane <covane@covane.edudar.dev>`.
6. **Baseline reading from local folders and cloud URLs (`covane --published <folder|url>`):**
   - Mutually exclusive with `--baseline`, `--pages-branch`, and `--pages-ref` (exit 64).
   - Reads `tests/*/totals.json` from a local folder or downloads only
     `tests/*/totals.json` from a cloud URL into a temp folder.
   - Provides baseline deltas, sparklines, and the **History** tab (`../index.html`).
7. **Cloud CLI backends, Windows `.cmd` support, retries, UI notice, and secret redaction:**
   - Zero Swift dependencies (D1). `CovaneCore` builds the exact CLI argument arrays for
     `aws` (with `--endpoint-url` for R2), `gcloud storage`, and `az storage blob` (relying
     on Azure's standard env vars such as `AZURE_STORAGE_AUTH_MODE=login`,
     `AZURE_STORAGE_CONNECTION_STRING`, `AZURE_STORAGE_KEY`, `AZURE_STORAGE_SAS_TOKEN`).
   - **Windows `.cmd`/`.bat` execution:** `Sources/CovaneCLI/Program.swift` wraps resolved
     `.cmd`/`.bat` executables (`gcloud.cmd`, `az.cmd`) via `cmd.exe /d /c` on Windows so
     all three cloud CLIs work across macOS, Linux, and Windows.
   - **Retries:** `CovaneCore` classifies transient storage errors (timeouts, 429
     throttling, 5xx responses, connection resets, temporary DNS failures). `CloudStorage`
     retries retryable operations (up to 2 retries with backoff; delay is injectable so
     unit tests have zero sleeps). Non-retryable errors (missing CLI, 403/auth, 404/missing
     bucket) fail immediately.
   - **Publish fails hard:** any storage error in `covane publish` exits 1. Before treating
     a bucket as empty (notably GCP where `gcloud storage ls` exits non-zero on no matches),
     Covane verifies bucket reachability so an auth/network error is never mistaken for an
     empty bucket.
   - **Report degrades gracefully with a visible UI notice:** when `--pages-branch`,
     `--pages-ref`, or `--published` fails to fetch/list the source or no discovered runs
     are readable (not a clean empty first run, and not partial skips when valid runs
     loaded), `covane` still exits 0 and builds the report, logs a **redacted** diagnostic
     on stderr, shows a subtle muted notice banner above the Coverage cards using a safe
     generic reason (never raw stderr or paths), and adds a one-line note to the Markdown
     job summary. `totals.json` schema stays unchanged (v1, D5).
   - **Secret redaction (`CovaneCore`):** all CLI/git error strings printed to stderr are
     scrubbed of sensitive tokens (URL credentials `user:pass@`, query parameters such as
     `sig`, `X-Amz-Signature`, `X-Amz-Security-Token`, `X-Amz-Credential`, `token`, `key`,
     `Authorization:` headers, Azure `AccountKey`/`SharedAccessSignature`, AWS access key
     IDs) so CI logs never leak secrets.
8. **GitHub Actions workflow, `covane-data` branch name, README and DESIGN.md:**
   - Rename the recommended history branch in Covane's CI and README from `gh-pages` to
     `covane-data` (keeping `--pages-branch`), clarifying that the branch is Covane's
     history store and freeing `gh-pages` for other uses.
   - `.github/workflows/ci.yml`: run `publish` on `ubuntu-24.04` (native Linux GNU `tar`
     for `actions/upload-pages-artifact`, cheaper runner, dogfoods Linux build + `--output`),
     running `covane publish ... --pages-branch covane-data --output build/pages` and
     `actions/upload-pages-artifact` (`path: build/pages`), followed by a separate `deploy`
     job (`ubuntu-latest`, `needs: publish`, `permissions: pages: write, id-token: write`,
     `environment: github-pages`, `concurrency: group: pages`, `cancel-in-progress: false`)
     running `actions/deploy-pages`. Use `ubuntu-latest` for `publish` in `README.md`.

## Commit sequence

Each commit is one logical change, targets <= 250 changed lines (hard limit 350), builds,
passes every check, and stops for review.

1. **`PublishDestination`, `GitRef`, `CommitAuthor`, and relaxed `runFolder` (`CovaneCore`, #37).**
   - Destination URL parser (local path including Windows drive/UNC paths via `"://"`,
     AWS S3, Cloudflare R2, GCP GCS, Azure Blob public and sovereign), Git ref resolution,
     commit author fallback chain, and safe-segment `PublishedLayout.runFolder`
     (shortening 40/64-char hex SHAs to 7 chars), with unit tests.
2. **`PublishOptions` and `ReportOptions` (`CovaneCore`, #38).**
   - `PublishOptions` (`Sources/CovaneCore/Options/PublishOptions.swift`): add `--output
     <folder|url>`, `--pages-ref <name|ref>`, `--remote <name>` (default `origin`; rejected
     without `--pages-branch`/`--pages-ref`); require at least one of
     `--pages-branch`/`--pages-ref` or `--output`; refuse `--pages-branch` + `--pages-ref`.
   - `ReportOptions` (`Sources/CovaneCore/Options/ReportOptions.swift`): add `--pages-ref
     <name|ref>`, `--published <folder|url>`, `--remote <name>` (rejected without
     `--pages-branch`/`--pages-ref`); refuse conflicting baseline sources.
   - Unit tests in `PublishOptionsTests`, `ReportOptionsTests`, `CommandHelpTests`.
3. **Secret redaction, retry classification, and baseline error UI notice (`CovaneCore`, #39).**
   - Pure secret redactor for CI stderr diagnostics, transient cloud-error classifier, and
     optional `baselineNotice: String?` on `CoverageSite` / `IndexPage` / `JobSummary`
     (under `Sources/CovaneCore/Site/` and `Web/`, with unit tests).
4. **Local `--output`, local `--published`, non-branch refs, `--remote`, author fallback,
   and UI notice (`CovaneCLI`, #40).**
   - Update `Sources/CovaneCLI/PagesBranch.swift` and `PagesWorktree.swift` to use
     resolved `GitRef`, `--remote`, and `CommitAuthor` (`ls-remote <remote> <fullRef>`
     without `--heads`).
   - Update `Sources/CovaneCLI/Publisher.swift`: refuse overlapping `--site` and local
     `--output`, branch/ref + local `--output` (exporting pushed or unchanged worktree
     excluding `.git`, preserving `.nojekyll` and `CNAME`), standalone local `--output`
     (staging in place without Git), and optional `--subject` outside Git.
   - Update `Sources/CovaneCLI/CovaneCommand.swift`: local `--published <folder>`,
     `--remote`, redacted stderr notes, and passing `baselineNotice` on fetch/read errors
     (only when source fails or no discovered runs are readable).
   - Real-input verification on scratch bare repo (`covane-data` and `refs/covane/pages`),
     a non-Git local folder, and a failed baseline fetch, served over `http://localhost` in
     both themes and phone width.
5. **Cloud CLI command builders (`CovaneCore`, #41).**
   - Pure, unit-tested command builders for AWS/R2 (`aws`), GCP (`gcloud`), and Azure
     (`az`): reachability check, fetch `tests/*/totals.json`, upload run folder (with
     deletion scoped strictly to `tests/<commit>/`), upload entry/history files, delete
     pruned prefix, and mirror directory (omitting `.nojekyll`, leaving `Cache-Control`
     unset).
6. **Cloud storage publishing, baseline reading with retries, and Windows `.cmd` support
   (`CovaneCLI`, #42).**
   - Update `Sources/CovaneCLI/Program.swift` to wrap `.cmd`/`.bat` executables via
     `cmd.exe /d /c` on Windows.
   - Add `CloudStorage` executor in `Sources/CovaneCLI/` with transient-error retries
     (injectable delay), secret-redacted stderr/errors, safe upload ordering, self-healing
     sync on unchanged branches, and hard failure on publish errors.
   - Wire into `Publisher.swift` and `CovaneCommand.swift` (`--published <url>` with UI
     notice on error).
   - End-to-end verification with stub `aws`, `gcloud`, and `az` binaries on `PATH`
     (empty bucket, second run with baseline deltas, commit overwrite cleanup, pruning,
     timeout retry, hard failure on 403, secret redaction in logs).
7. **CI, `README.md`, and `docs/DESIGN.md` (#43).**
   - Update `.github/workflows/ci.yml` to run `publish` on `ubuntu-24.04` with
     `--pages-branch covane-data --output build/pages` and `actions/upload-pages-artifact`,
     plus the `ubuntu-latest` `deploy` job (`actions/deploy-pages`).
   - Update `README.md` (`ubuntu-latest` for `publish`, `covane-data`, Classic note,
     `--pages-ref`, `--remote`, `--output`, `--published`, cloud URLs & env-var auth,
     `GIT_AUTHOR_NAME`/`GIT_AUTHOR_EMAIL`) and `docs/DESIGN.md` (D4, D6, D9).
8. **Verify on Covane's own repository** (maintainer step).
   - Copy existing `gh-pages` history to `covane-data`
     (`git push origin origin/gh-pages:refs/heads/covane-data`), switch GitHub Pages source
     to **GitHub Actions**, verify on pushes to `main`, and remove the old `gh-pages`
     branch.
9. **Release** (only when the maintainer asks).

## Verifying

- After every code commit:
  - `swift format lint --strict --recursive Package.swift Sources Tests`
  - `swift test`
  - `swift build --build-system native --triple x86_64-apple-macosx12.0`
- Real-input verification:
  - Commit 4: `covane` + `covane publish` against a scratch bare repo (`covane-data` and
    `refs/covane/pages`), a non-Git directory, and a failing baseline fetch; inspect
    rendered pages (including the baseline error notice banner) via `python3 -m
    http.server` in light and dark themes and at phone width.
  - Commit 6: end-to-end tests of AWS S3, Cloudflare R2, GCP GCS, and Azure Blob URLs
    (shorthand and HTTPS) with stub CLIs covering empty bucket, `--published` baseline,
    incremental upload order, commit overwrite cleanup, pruning, transient timeout retry,
    hard failure on 403, and redacted stderr output.
  - Step 8: real GitHub Actions deployment on Covane's own repository.
