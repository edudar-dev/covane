# Documentation Archive

This directory is **frozen**. Files under `plans/` are historical records of shipped or
superseded work and must not be edited to track current behaviour.

- Current behaviour and contracts live in [docs/spec/](../spec/README.md).
- Settled and superseded decisions live in [docs/DECISIONS.md](../DECISIONS.md).
- Release packaging, channels, and the website live in
  [docs/DISTRIBUTION.md](../DISTRIBUTION.md).
- New plans, multi-part work, and review fix lists live in
  [GitHub issues](https://github.com/edudar-dev/covane/issues).

Links inside archived plans may still reference the retired `docs/DESIGN.md` file or its
original relative path. Use the lookup table below to find where each legacy decision now
lives.

## Historical plans (`plans/`)

| Plan | Status in archive | Settled home |
|---|---|---|
| [ci-simplification.md](plans/ci-simplification.md) | Shipped / superseded by reusable workflows and Actions | [publishing-and-ci.md](../spec/publishing-and-ci.md#actions-and-reusable-workflows) (D9, D17) |
| [cross-platform-ci.md](plans/cross-platform-ci.md) | Done (macOS, Linux, Windows CI and releases) | [spec/README.md](../spec/README.md#platform-and-build-constraints) (D1), [DISTRIBUTION.md](../DISTRIBUTION.md#releases-and-channels) (D11) |
| [html-templating.md](plans/html-templating.md) | Done (HTML, CSS, JS moved into embedded templates/assets) | [report-ui.md](../spec/report-ui.md#static-site-layout) (D3), [spec/README.md](../spec/README.md#package-architecture) (D1) |
| [packaging.md](plans/packaging.md) | Superseded by `edudar-dev/cli-pack` | [DISTRIBUTION.md](../DISTRIBUTION.md#releases-and-channels) (D11, D14) |
| [pages-actions.md](plans/pages-actions.md) | Shipped (GitHub Pages via Actions and cloud publishing) | [publishing-and-ci.md](../spec/publishing-and-ci.md#covane-publish) (D9, D16, D17) |
| [project-layout-and-cli-tests.md](plans/project-layout-and-cli-tests.md) | Implemented (`CovaneCLI` target, `CovaneCore` subfolders) | [spec/README.md](../spec/README.md#package-architecture) (D1) |
| [project-structures.md](plans/project-structures.md) | Done (diverse project layouts and JUnit test groups) | [tests-and-history.md](../spec/tests-and-history.md#junit-inputs-and-test-groups) (D10) |
| [publish-action.md](plans/publish-action.md) | Shipped (publishing built into `covane` and Actions) | [publishing-and-ci.md](../spec/publishing-and-ci.md#covane-publish) (D9) |
| [regions-coverage.md](plans/regions-coverage.md) | Done (region coverage metric added) | [coverage-and-data.md](../spec/coverage-and-data.md#counts-and-metrics) (D2) |
| [regions-parity.md](plans/regions-parity.md) | Done (regions displayed alongside lines) | [report-ui.md](../spec/report-ui.md#regions) (D4) |
| [report-chart-readability.md](plans/report-chart-readability.md) | Done (header and history chart readability) | [report-ui.md](../spec/report-ui.md#coverage-page) (D4), [tests-and-history.md](../spec/tests-and-history.md#history-covane-history) (D7) |
| [report-design.md](plans/report-design.md) | Implementation complete (report redesign) | [report-ui.md](../spec/report-ui.md#coverage-page) (D4) |
| [report-history.md](plans/report-history.md) | Shipped (tabs, per-commit history, deltas, branches) | [coverage-and-data.md](../spec/coverage-and-data.md#run-totals-totalsjson) (D5, D6), [tests-and-history.md](../spec/tests-and-history.md#history-covane-history) (D7) |
| [report-visual-feedback.md](plans/report-visual-feedback.md) | Complete (visual follow-ups from report review) | [report-ui.md](../spec/report-ui.md#coverage-page) (D4), [tests-and-history.md](../spec/tests-and-history.md#tests-page) (D7, D10) |
| [setup-simplification.md](plans/setup-simplification.md) | Done (frozen; setup Action without inline script) | [publishing-and-ci.md](../spec/publishing-and-ci.md#actions-and-reusable-workflows) (D9) |
| [website.md](plans/website.md) | Done (`covane.edudar.dev` Cloudflare Worker) | [DISTRIBUTION.md](../DISTRIBUTION.md#website) (D12) |

`plans/report-design/` holds the frozen static HTML/CSS mockups and sample outputs created
for `report-design.md`.

## Legacy `docs/DESIGN.md` lookup (`D1`–`D12`)

`docs/DESIGN.md` was retired when current behaviour moved to `docs/spec/` and
`docs/DISTRIBUTION.md`, and decision records moved to `docs/DECISIONS.md`. Legacy IDs
`D1`–`D12` were preserved; `D13`–`D17` were extracted during the split and live in
[docs/DECISIONS.md](../DECISIONS.md).

| Legacy ID | Topic | Decision record | Current home |
|---|---|---|---|
| D1 | Swift package, `CovaneCore` library, thin `CovaneCLI`, macOS 12 floor | [DECISIONS.md](../DECISIONS.md) (D1) | [spec/README.md](../spec/README.md#package-architecture) |
| D2 | `llvm-cov export` JSON input and segment-based line states | [DECISIONS.md](../DECISIONS.md) (D2) | [coverage-and-data.md](../spec/coverage-and-data.md#parsing-llvm-cov-export-json) |
| D3 | Static site output with relative paths | [DECISIONS.md](../DECISIONS.md) (D3) | [report-ui.md](../spec/report-ui.md#static-site-layout) |
| D4 | Report look, themes, palettes, `covane colors`, and badges | [DECISIONS.md](../DECISIONS.md) (D4) | [report-ui.md](../spec/report-ui.md#coverage-page) |
| D5 | `totals.json` per-run summary format | [DECISIONS.md](../DECISIONS.md) (D5) | [coverage-and-data.md](../spec/coverage-and-data.md#run-totals-totalsjson) |
| D6 | `--baseline` and discovered baseline comparisons | [DECISIONS.md](../DECISIONS.md) (D6) | [coverage-and-data.md](../spec/coverage-and-data.md#baselines) |
| D7 | `covane history` chart, table, and run listing | [DECISIONS.md](../DECISIONS.md) (D7) | [tests-and-history.md](../spec/tests-and-history.md#history-covane-history) |
| D8 | `covane unavailable` runs without coverage | [DECISIONS.md](../DECISIONS.md) (D8) | [coverage-and-data.md](../spec/coverage-and-data.md#unavailable-runs) |
| D9 | CI publishing to `covane-data`, GitHub Pages, and cloud storage | [DECISIONS.md](../DECISIONS.md) (D9) | [publishing-and-ci.md](../spec/publishing-and-ci.md#covane-publish) |
| D10 | Labelled JUnit test groups and Tests page | [DECISIONS.md](../DECISIONS.md) (D10) | [tests-and-history.md](../spec/tests-and-history.md#junit-inputs-and-test-groups) |
| D11 | Release repackaging through `edudar-dev/cli-pack` | [DECISIONS.md](../DECISIONS.md) (D11) | [DISTRIBUTION.md](../DISTRIBUTION.md#releases-and-channels) |
| D12 | Project website as one Cloudflare Worker | [DECISIONS.md](../DECISIONS.md) (D12) | [DISTRIBUTION.md](../DISTRIBUTION.md#website) |
