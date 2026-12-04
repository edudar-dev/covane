# Plan: support diverse project structures

Status: reviewed 2026-12-03; ready to implement. Priority P0 (commit 1), P1 (commits 2–5),
P2 (commit 6).

## Context

Covane works smoothly for a single-root SwiftPM package (such as `covane` itself), where
`Sources/<Module>/` sits at the repository root and `swift test` is the only test runner.
Using Covane on a macOS app repository (`twin-panes`, which has an Xcode app target in
`TwinPanes/`, a SwiftPM package in `TwinPanesKit/`, and a separate app smoke test and
verification scripts) surfaced five gaps that also affect multi-module repositories, CLIs
with integration tests, and monorepos:

1. **Subdirectory execution breaks `--pages-branch` (P0).** `PagesBranch.runs()` runs
   `git ls-tree -d --name-only FETCH_HEAD tests/` without `--full-tree`. When `covane`
   runs inside a nested package (`cd TwinPanesKit && covane ...`), `git ls-tree` resolves
   `tests/` relative to the working directory and looks for `TwinPanesKit/tests/`. It
   returns nothing, so the report gets no baseline deltas and single-dot sparklines, even
   though `covane publish` (run from the repository root) builds a multi-run history page.
2. **No `--package-path` for nested SwiftPM packages (P1).** Without `--export`,
   `exportSwiftPMCoverage` (D2) inspects the current directory. Callers with a package in
   a subfolder must `cd` into it, which triggers the bug above and forces `../` paths on
   `--output` and `--junit`.
3. **Single `--sources` root (P1).** `CoverageSite` (D2, D3) accepts one `--sources`
   folder and takes the first path segment below it as the module name. In a repository
   with both `TwinPanes/` (flat app target) and `TwinPanesKit/Sources/<Module>/` (SwiftPM
   modules), passing `--sources .` collapses every package module into `TwinPanesKit` and
   risks including `Tests/` or scripts that appear in the export.
4. **Non-JUnit tests are invisible on `tests.html` (P1).** Named JUnit groups (D10) cover
   `swift test`, `pytest`, and `cargo nextest`, but app smoke tests (`"Twin Panes"
   --smoke-test`), CLI smoke tests, entitlement checks, and custom scripts do not emit
   JUnit XML. Callers either leave them out of the report or hand-roll XML in shell.
5. **No progress or regression signals for smoke and other test groups (P1).** Merging
   smoke-test profiles into unit-test coverage produces false coverage (executing lines on
   startup without asserting behavior). Smoke tests should instead be quantified by what
   they prove: scenario count, execution duration (catching startup and end-to-end latency
   regressions), baseline deltas on `tests.html`, and pass/fail status across commits on
   `History`.

## Target

An app repository with a nested SwiftPM package and a separate smoke test runs `covane`
from the repository root. Unit tests produce coverage; smoke tests run before the report
so their JUnit XML is included, while Thread Sanitizer (which rebuilds `.build`) runs
after:

```yaml
- name: Package tests
  id: tests
  run: |
    mkdir -p build/report/unit build/report/smoke
    swift test --parallel --enable-code-coverage \
      --xunit-output build/report/unit/tests.xml --package-path TwinPanesKit

- name: Smoke test
  id: smoke
  continue-on-error: true
  run: |
    covane record --output build/report/smoke/launch.xml \
      --suite smoke --name "App launch" \
      -- "$APP/Contents/MacOS/Twin Panes" --smoke-test

- name: Test report
  id: report
  if: ${{ !cancelled() && steps.tests.outcome == 'success' }}
  run: |
    covane --package-path TwinPanesKit --output build/report/site \
      --junit unit=build/report/unit --junit smoke=build/report/smoke \
      --title "Twin Panes" --pages-branch gh-pages --summary "$GITHUB_STEP_SUMMARY"
```

When a repository has unit tests spanning multiple roots (for example an Xcode unit-test
target in `TwinPanes/` alongside `TwinPanesKit/Sources/`), it passes `--export` with
repeatable `--sources`:

```bash
covane --export coverage.json --output build/report/site \
  --sources TwinPanesKit/Sources --sources TwinPanes=TwinPanes \
  --junit unit=build/report/unit --junit smoke=build/report/smoke
```

## Decisions

1. **`PagesBranch` reads `tests/` from the repository root (`--full-tree`).**
   `git ls-tree -d --name-only --full-tree FETCH_HEAD tests/` always lists `tests/<sha>`
   at the root of the Pages branch regardless of the caller's working directory.
   `git show FETCH_HEAD:<path>` already resolves from the repository root.
2. **Keep one coverage dataset (unit tests only); add `--package-path <folder>`.**
   Line and region coverage stay scoped to unit tests so smoke tests never inflate
   coverage with unasserted startup paths. `--package-path <folder>` is optional and
   mutually exclusive with `--export` (usage error, status 64): it passes
   `--package-path <folder>` to `swift package describe`, `swift build --show-bin-path`,
   and `swift test --show-codecov-path`, and defaults `--sources` to `<folder>/Sources`
   when `--sources` is omitted. Projects combining multiple unit-test binaries keep
   `xcrun llvm-profdata merge` + `xcrun llvm-cov export -object` outside Covane,
   documented in `README.md`.
3. **Repeatable `--sources [label=]<folder>`.**
   Mirrors `--junit [label=]<path>` (D10):
   - Unlabelled (`--sources TwinPanesKit/Sources`): strips the folder prefix and uses the
     first remaining path segment as the module name, matching D3 and preserving exact
     path continuity with existing `totals.json` baselines.
   - Labelled (`--sources TwinPanes=TwinPanes`): strips the folder prefix and prepends
     `<label>/`, so every file in that folder belongs to module `<label>`.
   - Overlapping roots on disk or duplicate relative paths across roots fail with an
     explicit error.
   - Files outside all given roots are counted in `filesOutsideSources` and excluded as
     today (D2).
4. **`covane record` wraps any command into JUnit XML.**
   `covane record --output <file.xml> --suite <name> --name <case> -- <command> [args...]`
   runs the command, streams stdout and stderr live while buffering them, measures elapsed
   time, writes a standard single-case JUnit XML file (recording failure details and
   captured output on non-zero exit), and exits with the wrapped command's own exit code.
   Because it emits standard JUnit XML, it composes directly with `--junit <label>=<path>`
   on `covane`, `covane unavailable`, and `covane publish`. Multi-scenario smoke runners
   can emit multi-case JUnit XML directly, and multiple `covane record` files in one
   folder merge automatically under `--junit smoke=<folder>` (D10).
5. **Quantify test groups with counts, duration, baseline deltas, and History status.**
   - **`totals.json` (D5):** add optional `seconds: Double?` to `RunTotals.TestGroup`
     (sum of case durations when any case in the group recorded `time`; nil otherwise).
     Format version remains `1`; older files decode with `seconds == nil`.
   - **`tests.html` (D10):** pass the optional baseline `RunTotals?` into `TestsPage`.
     Each group card (and `All groups`) displays its total count, formatted duration when
     recorded, and baseline deltas (count delta such as `+2` / `-1`, duration delta such
     as `+0.4s` / `-0.2s`, and `new` for a group absent from the baseline).
   - **`History` (D7):** add one compact `Tests` column to the run table when any run
     recorded test counts or groups. Each cell shows compact per-group status/counts (for
     example `unit 905 · smoke 12`, highlighting failed groups in red) and links to
     `<commit>/tests.html` when `hasTestsPage` is true. Omitted at phone width alongside
     Date, Branches, and Conditions.
6. **`covane publish` keeps valid coverage when a non-coverage test stage fails.**
   When unit tests succeed (so coverage is valid) and a later stage such as `smoke` fails,
   CI still builds and publishes the full report: unit coverage stays intact on the
   coverage page and history chart, while the failed `smoke` group is visibly flagged on
   `tests.html` and in the `Tests` column of `History`. `unavailable` (D8, D9) remains
   strictly for runs where coverage itself could not be produced (unit tests failed or
   skipped, or report build failed). No new `publish` flags are needed.

## Not planned

- Merging smoke-test coverage into unit-test coverage, or adding separate coverage tabs
  per test type: line coverage from smoke tests is false coverage.
- Wrapping `llvm-profdata merge` / `llvm-cov export` in a new `covane export` subcommand:
  two `xcrun` lines in CI are simpler and avoid chasing build-system paths.
- Parsing Xcode `.xcresult` bundles directly: `xccov` does not emit `llvm-cov export`
  segments (D2).
- Separate History trend charts for test counts or duration: keep the History chart
  focused on coverage; the `Tests` column and `tests.html` card deltas cover test-group
  tracking cleanly.
- Changing `totals.json` format version (D5): all additions are optional fields on
  version 1.

## Commits

1. **(P0) Fix `PagesBranch` in subdirectories.**
   Pass `--full-tree` to `git ls-tree` in `Sources/covane/PagesBranch.swift`. Add a test
   that runs from a nested directory inside a git repository with a `gh-pages` branch and
   verifies all published runs are read. Update D6 in `docs/DESIGN.md` to note that
   `tests/` is always read from the branch root.
2. **(P1) Add `--package-path <folder>` to `covane`.**
   Add `packagePath` to `ReportOptions`, reject `--package-path` with `--export`, pass it
   to `exportSwiftPMCoverage`, and default `--sources` to `<package-path>/Sources`. Add
   option-parsing and export-argument tests; update D2 in `docs/DESIGN.md` and `README.md`.
3. **(P1) Support repeatable `--sources [label=]<folder>`.**
   Add `SourceRoot` in `CovaneCore`, update `ReportOptions` and `CoverageSite` to match
   files against multiple roots with optional module labels, and reject overlapping roots
   or colliding relative paths. Add unit tests for unlabelled, labelled, mixed, and
   colliding roots; update D2 and D3 in `docs/DESIGN.md` and `README.md`.
4. **(P1) Add `covane record` for non-JUnit commands.**
   Add `RecordOptions` and a pure JUnit XML encoder in `CovaneCore`, and command execution
   (live streaming + buffering, duration measurement, exit-code passthrough) in
   `Sources/covane/`. Verify round-trip parsing through `TestResults` and end-to-end
   rendering on `tests.html` for both passing and failing commands. Update `docs/DESIGN.md`
   and `README.md`.
5. **(P1) Track test-group duration, `tests.html` card deltas, and History `Tests` column.**
   Add optional `seconds` to `RunTotals.TestGroup`, pass `baseline` to `TestsPage` to
   render count and duration deltas on group cards, and add the compact `Tests` column to
   `HistoryPage` linking to `<commit>/tests.html` with failure highlighting (omitted at
   phone width). Update D5, D7, and D10 in `docs/DESIGN.md`.
6. **(P2) Document multi-root app and CLI CI workflows.**
   Add concise CI recipes to `README.md` for a macOS app + nested SwiftPM package + smoke
   test (including keeping coverage unit-only while failing smoke tests still publish
   unit coverage + red smoke results) and for a CLI + smoke tests.

## Verification

- Each code commit runs `swift format lint --strict --recursive Package.swift Sources Tests`,
  `swift test`, and `swift build --build-system native --triple x86_64-apple-macosx12.0`.
- Commit 1: verify on a real git repository from a nested subdirectory that
  `--pages-branch` loads all published runs and renders multi-point sparklines and deltas.
- Commits 3–5: generate a real report with multiple `--sources` roots and `covane record`
  smoke results (both passing and failing), and inspect `index.html`, `tests.html`, and
  `tests/index.html` in both light and dark themes and at phone width over
  `python3 -m http.server`.
