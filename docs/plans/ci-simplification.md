# Plan: simplify GitHub Actions CI integration

Status: draft, waiting for review.

Priority: **P2**, because adopting Covane in GitHub Actions currently takes ~50 lines of
Covane-specific YAML across three jobs (67 lines for the full sample in `README.md`), plus
another ~35 lines if a repository also publishes failed runs.

## Context

- The sample CI in `README.md` has 67 lines: 16 for the trigger, checkout, and test step,
  11 for `setup`, `covane`, and `upload-artifact` in the `test` job, 24 for `publish`, and
  16 for `deploy`.
- Publishing failed runs (as in `.github/workflows/ci.yml`) adds `outcomes.env` and three
  separate artifacts (`report-outcomes`, `test-report`, `test-results`).
- GitHub Actions enforces two hard constraints for GitHub Actions Pages
  (`actions/deploy-pages`):
  1. `environment: github-pages` and `permissions:` can only be set on a job, not inside a
     composite Action. Putting `environment: github-pages` on the `test` job breaks pull
     requests (default environment protection restricts deployments to `main`) and exposes
     write permissions to code under test on same-repo PRs (rejected in `DESIGN.md` D9).
  2. Calling a reusable workflow requires the caller job to declare the permission ceiling
     (`contents: write`, `pages: write`, `id-token: write`); jobs inside the reusable
     workflow can narrow permissions, never widen them.
- All report, history, pruning, retry, and outcome-mapping logic already lives in the
  unit-tested `covane` binary (`DESIGN.md` D1, D9), so thin Actions and reusable workflows
  can hide the GitHub Actions plumbing without duplicating core logic.

## Decisions

1. **Auto-infer `--run-url` from CI environment variables (`CovaneCore` + `CovaneCLI`):**
   - When `--run-url` is omitted in `covane publish` or `covane unavailable`, resolve it in
     `CovaneCore` (pure, no I/O) from standard CI env vars:
     - GitHub Actions: `$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID`.
     - GitLab CI: `$CI_JOB_URL`.
   - An explicit `--run-url` always wins. Invalid or incomplete env vars are ignored (leaving
     `runURL` nil).
   - Keep `--summary` and `--pages-ref` explicit in the CLI so local runs have no hidden
     side effects; the GitHub Action supplies those defaults instead.
2. **Root composite report Action (`action.yml`, `uses: edudar-dev/covane@vX.Y.Z`):**
   - Installs `covane` matching `github.action_ref` via `setup/install.sh` unless `covane`
     is already on `PATH` (preserving `edudar-dev/covane/setup@vX.Y.Z` for users who run
     `covane time` or `covane record` before reporting).
   - Defaults `--output` to `$RUNNER_TEMP/covane/site`, `--title` to
     `${{ github.event.repository.name }}`, `--pages-ref` to `covane-data`, and `--summary`
     to `$GITHUB_STEP_SUMMARY`.
   - Accepts optional inputs: `export`, `package-path`, `sources`, `junit`, `test-timing`,
     `title`, `pages-ref`, `published`, `remote`, `tests-outcome` (default `success`),
     `artifact-name` (default `covane-report`), `upload-artifact` (default `true`), and
     `version`.
   - Bundles `site/`, a small `meta.json` (`title`, `pagesRef`, `testsOutcome`,
     `reportOutcome`, `junit` labels, `timing`), and any JUnit/timing files needed on
     failure into one `covane-report` artifact via `actions/upload-artifact`.
   - Publishing failed runs requires only `id: tests`, `if: ${{ !cancelled() }}`, and
     `tests-outcome: ${{ steps.tests.outcome }}` on the report step.
3. **Reusable publish + deploy workflow (`.github/workflows/publish.yml`):**
   - Called with `uses: edudar-dev/covane/.github/workflows/publish.yml@vX.Y.Z` on `push`
     to `main`, with `permissions: { contents: write, pages: write, id-token: write }`.
   - Contains two least-privilege jobs internally:
     - `publish` (`ubuntu-latest`, `permissions: { contents: write }`, concurrency
       `covane-data`): downloads `covane-report` (`continue-on-error: true`), reads
       `meta.json`, installs `covane` at the version parsed from `${{ job.workflow_ref }}`
       (with `version:` input fallback and `SHA256SUMS.txt` verification), runs
       `covane publish --pages-ref ... --output build/pages ...`, and calls
       `actions/upload-pages-artifact`.
     - `deploy` (`ubuntu-latest`, `permissions: { pages: write, id-token: write }`,
       `environment: github-pages`, concurrency `pages`): calls `actions/deploy-pages`.
   - Because `publish.yml` is only invoked on `push` to `main`, fork PRs never call it and
     the caller's `test` job stays strictly `contents: read` (D9).
   - Reduces Covane config added to any existing CI workflow from ~51 lines to **~6–8 lines**
     (1–3 lines in `test` + 5 lines for `publish`).
4. **Companion composite Action for Classic `gh-pages` and cloud storage (`publish/action.yml`):**
   - Because GitHub validates caller permissions against all jobs in a reusable workflow
     even when skipped by `if:`, Classic `gh-pages` branch and cloud storage (`s3://`,
     `gs://`, `wasbs://`, R2) users should not have to grant `pages: write` / `id-token: write`.
   - `uses: edudar-dev/covane/publish@vX.Y.Z` downloads `covane-report`, reads `meta.json`,
     installs `covane`, and runs `covane publish` with `--pages-ref` and/or `--output`.
5. **Turnkey SwiftPM reusable workflow (`.github/workflows/swift.yml`):**
   - Layered on top of Decisions 2 and 3 for standard SwiftPM packages, enabling a **5-line**
     `.github/workflows/ci.yml`:
     ```yaml
     on: { push: { branches: [main] }, pull_request: {} }
     jobs:
       ci:
         uses: edudar-dev/covane/.github/workflows/swift.yml@v0.9.0
         permissions: { contents: write, pages: write, id-token: write }
     ```
   - `test` job (`permissions: { contents: read }`) checks out, installs `covane`, builds
     tests with coverage, times `swift test --skip-build --enable-code-coverage` with
     `covane time`, and runs the report Action; `publish` and `deploy` run on `push` to
     `main`.
   - Optional inputs: `runs-on` (default `macos-15`), `swift-version`, `package-path`,
     `title`, `test-args`, `pages-ref` (default `covane-data`), `publish-on-failure`
     (default `true`), `version`.

## Commit sequence

Each commit is one logical change, targets <= 250 changed lines (hard limit 350), builds,
passes every check, and stops for approval.

1. **Auto-infer `--run-url` from CI environment variables (`CovaneCore` + `CovaneCLI`).**
   - Add pure `CIRunURL` resolver in `CovaneCore` with unit tests.
   - Wire into `covane publish` and `covane unavailable` when `--run-url` is omitted.
2. **Root composite report Action (`action.yml`).**
   - Add `action.yml` (and helper script if needed) reusing `setup/install.sh`, defaulting
     output/title/pages-ref/summary, writing `meta.json`, and uploading `covane-report`.
3. **Reusable publish + deploy workflow and `publish` Action (`.github/workflows/publish.yml`, `publish/action.yml`).**
   - Add `.github/workflows/publish.yml` (`publish` + `deploy` jobs, `job.workflow_ref`
     version resolution, `meta.json` reading).
   - Add `publish/action.yml` for Classic `gh-pages` and cloud storage targets.
4. **Turnkey SwiftPM reusable workflow (`.github/workflows/swift.yml`).**
   - Add `.github/workflows/swift.yml` combining `test` (`contents: read`), `publish`, and
     `deploy`.
5. **Documentation (`README.md` and `docs/DESIGN.md`).**
   - Update `README.md` "Use in CI" to lead with the ~6–8 line universal setup and the
     5-line SwiftPM turnkey workflow, keeping the raw-CLI example for advanced/non-GitHub
     setups.
   - Document the Actions and reusable workflows in `docs/DESIGN.md` (D9).
6. **Real-repository verification** (maintainer step).
   - Verify on a real GitHub repository before tagging a release.

## Verifying

- After commit 1 (Swift changes):
  - `swift format lint --strict --recursive Package.swift Sources Tests`
  - `swift test`
  - `swift build --build-system native --triple x86_64-apple-macosx12.0`
- After commits 2–4 (Actions and workflows):
  - Validate shell scripts with `shellcheck` (when available) and test the report/meta
    bundling script locally against a scratch directory.
- Step 6 (real GitHub Actions verification):
  - First run with no `covane-data` branch (creates orphan branch and deploys Pages).
  - Second run (shows baseline deltas and sparklines).
  - Failing test run (publishes `unavailable` page with JUnit results and CI run link).
  - Fork pull request against both Option 1 (`action.yml` + `publish.yml`) and Option 2
    (`swift.yml`) to confirm `GITHUB_TOKEN` read-only downgrade does not cause a
    `startup_failure`.
