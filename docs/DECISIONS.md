# Decisions

Compact ledger of settled and superseded choices. Cite decisions by ID. Current behaviour
lives in [spec/](spec/README.md), releases and the website in
[DISTRIBUTION.md](DISTRIBUTION.md), and planned work in
[GitHub issues](https://github.com/edudar-dev/covane/issues).

| ID | Decision | Status | Rationale & Spec |
|---|---|---|---|
| D1 | Swift package with pure-value `CovaneCore` library, thin `CovaneCLI`, embedded web assets, Foundation only, and macOS 12 floor | Active | Zero runtime file I/O keeps core testable and releases a single binary ([architecture](spec/README.md#package-architecture)) |
| D2 | `llvm-cov export` JSON input (v2/v3), segment-based line states, distinct line totals, and `summary.regions` counts | Active | Avoids per-function double counting of lines and matches `llvm-cov show` ([coverage and data](spec/coverage-and-data.md#parsing-llvm-cov-export-json)) |
| D3 | Static site output with relative paths, `TemplateRenderer`, inline JS, and Markdown summary | Active | No checkout paths leak into reports and pages remain readable without scripts ([static site layout](spec/report-ui.md#static-site-layout)) |
| D4 | Editorial light/dark design, side rail, series/project/tinted palettes, `covane colors`, and fixed-look SVG badges | Active | Thin rules, serif hierarchy, accessible contrast, and standalone badges without third-party services ([report UI](spec/report-ui.md#coverage-page)) |
| D5 | `totals.json` format version `1` with sorted keys and additive optional fields | Active | Deterministic output and forward compatibility without breaking existing readers ([run totals](spec/coverage-and-data.md#run-totals-totalsjson)) |
| D6 | Delta comparisons via explicit `--baseline` (strict) or discovered `--pages-ref`/`--published` (optional) | Active | Explicit requests fail fast on bad baselines; discovered runs degrade gracefully with notices ([baselines](spec/coverage-and-data.md#baselines)) |
| D7 | `covane history` renders an inline SVG chart, interactive paginated table, flags, and optional `git HEAD` metadata | Active | Keeps charts usable without scripts and avoids repeating `git` calls in every workflow ([history](spec/tests-and-history.md#history-covane-history)) |
| D8 | `covane unavailable` records no-coverage runs and failed report runs still write `--summary` | Active | Keeps CI failures visible in history and job summaries without breaking baseline selection ([unavailable runs](spec/coverage-and-data.md#unavailable-runs)) |
| D9 | Publish every `main` commit via `covane publish`, Actions, reusable workflows, and dogfooded CI builds | Active | Exercises the adopter CLI path and keeps PR checks strictly read-only ([publishing and CI](spec/publishing-and-ci.md#covane-publish)) |
| D10 | Labelled JUnit test groups, `covane time`, `covane record`, and the grouped Tests page | Active | Captures non-overlapping elapsed runtimes and unifies XCTest, Swift Testing, and non-JUnit suites ([tests and history](spec/tests-and-history.md#junit-inputs-and-test-groups)) |
| D11 | Repackage GitHub Releases across Homebrew, npm, PyPI, and installers using `edudar-dev/cli-pack` | Active | Shares packaging and macOS floor checks instead of maintaining repo-local scripts ([releases](DISTRIBUTION.md#releases-and-channels)) |
| D12 | One Cloudflare Worker (`covane-site`) serves `covane.edudar.dev`, installer proxies, and live preview, deployed via Workers Builds | Active | Avoids GitHub-stored Cloudflare tokens and REST API rate limits ([website](DISTRIBUTION.md#website)) |
| D13 | Pin a released `covane` binary (`scripts/covane.lock`) in Covane's own CI | Superseded by D9 | Delayed every report feature by a release; CI now builds from the commit under test ([Covane CI](spec/publishing-and-ci.md#covanes-own-ci)) |
| D14 | Maintain repository-owned packaging and publish scripts under `packaging/` | Superseded by D11 | Duplicated shared tooling now provided by `edudar-dev/cli-pack` ([releases](DISTRIBUTION.md#releases-and-channels)) |
| D15 | Recover SwiftPM `*.profraw` files after test failures and mark runs `incompleteCoverage: true` | Active | Preserves partial coverage while excluding incomplete runs from baselines and trends ([export generation](spec/coverage-and-data.md#generating-an-export)) |
| D16 | Shell out to `aws`, `gcloud`, or `az` for cloud object-storage publishing and `--published` baselines | Active | Supports S3, R2, GCS, and Azure without adding dependencies beyond Foundation ([publishing](spec/publishing-and-ci.md#covane-publish)) |
| D17 | Split reusable `.github/workflows/publish.yml` from `scripts/publish/action.yml` for least-privilege permissions | Active | Avoids requiring `pages: write` and `id-token: write` for classic `gh-pages` and cloud targets ([Actions and workflows](spec/publishing-and-ci.md#actions-and-reusable-workflows)) |
