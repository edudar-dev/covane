# Covane

[![Covane line and region coverage](https://edudar-dev.github.io/covane/badge.svg)](https://edudar-dev.github.io/covane/tests/)

Covane turns the JSON from `llvm-cov export` into a static HTML coverage report and a
Markdown summary for CI job pages. It works for any project whose coverage comes from
llvm-cov: SwiftPM and Xcode projects, clang C and C++, Rust through `cargo llvm-cov`.

Covane's own report is published on every push to `main`:
[edudar-dev.github.io/covane](https://edudar-dev.github.io/covane/tests/).

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/coverage-dark.png">
  <img alt="Coverage page: line and region coverage with trend lines and missed counts in
  a side rail, beside a table of files with Lines and Regions columns"
  src="docs/images/coverage-light.png">
</picture>

## What you get

- **Coverage page.** Line and region coverage are fully supported across all languages.
  Each has a large figure, baseline change and trend line, with missed line and region
  counts below. This summary stands above the files, or in a side rail on wide screens.
- **File table.** A collapsible tree starting at each module (the first folder under the
  sources folder), folding out nested subfolders and files with chevrons (top-level
  files render as plain rows). Under one row of headings, **Lines** and **Regions** each
  open their coverage, missed and change columns. The Overall bar averages the row's
  coverage percentages (with lines alone it is line coverage). Sorting by **File** keeps
  folders before files at each level, sorting each group by name in either direction.
  The first module starts open, and the browser remembers manual folder expansion per
  report. A filter finds files by path and temporarily opens matching branches; clearing
  it restores manual expansion. A **Compact** checkbox hides missed counts and reduces
  row padding. On phones the table keeps the file name and primary coverage percentages.
- **Branches and Conditions** (MC/DC) have partial support: columns and summary figures
  show covered of total with a percentage when the export has that data. Phones leave the
  columns out.
- **Source pages.** A way back to the files, the path, and line and region totals with
  missed counts. Line numbers, hit counts and a state stripe (covered, partly covered,
  missed) sit apart from the code; missed lines and never-run regions stay highlighted
  when hovered or selected. A minimap of gaps, and **Previous** / **Next** buttons (or
  `p` / `n`) that step through them while counting "Gap 3 of 12". Long lines scroll
  inside the page.
- **Tests page** from labelled JUnit XML: passed of total (with **Elapsed test time**
  when measured via `covane time` or `--test-timing`, and baseline changes), a tab for
  each group, the five slowest tests beside them on wide screens, search and **Failed
  only**, failures first with their messages, then each group's suites nested by
  sub-module or suite segment and folding out their cases. Optional `covane.*` testcase
  `<properties>` surface inline below the test name (see
  [docs/spec/tests-and-history.md](docs/spec/tests-and-history.md#test-metadata-covane-junit-properties)).
- **History page** with a coverage chart and per-run changes, including runs without
  data and links to each run's test results. The chart dates the first run of each day and
  shades the runs the table is showing. Rest the pointer on the chart, or click or
  tap it, to turn the table to that run (just passing over it leaves the table alone), or
  focus a commit to highlight it in the chart. Older runs are on further pages, each as
  long as fits the window and at least ten runs. Dates follow the viewer’s locale and time
  zone.
- Every page has a masthead with the project and tabs linking the others, and every page
  but History a commit line (short commit, subject and build time). Build time follows the
  viewer’s locale and time zone, falling back to UTC with scripts disabled. Standalone
  reports have no History tab, and the Tests tab appears when there is a results page.
- Light and dark themes, usable at phone width, readable with scripts off.
- Your own colour scheme and icon, from a settings file or options (see
  [Personalise a report](#personalise-a-report)).
- Relative paths only, so the site can go to GitHub Pages or a CI artifact as is. No
  checkout path appears in it.
- A Markdown summary for the CI job page, and `totals.json` for comparing runs.

Line totals count each line once, so they differ slightly from `llvm-cov report`, which
counts lines per function.

## Screenshots

All taken from Covane's report on its own tests.

A source page, with regions that never ran highlighted and the minimap on the right:

![Source page with hit counts, gutter stripes and highlighted never-run
regions](docs/images/source.png)

The history across commits:

![History page: a chart of line and region coverage over a table of
commits](docs/images/history.png)

Test results, grouped by label:

![Tests page: passed tests and elapsed time beside a folded-out
suite](docs/images/tests.png)

On a phone:

<p>
  <img alt="Coverage page at phone width" src="docs/images/phone-coverage.png" width="320">
  <img alt="Source page at phone width, dark theme" src="docs/images/phone-source.png"
  width="320">
</p>

## Installing

Covane runs on macOS 12 or later (Apple silicon and Intel; releases before 0.4.0 need
macOS 15), Linux (`x64` and `arm64`), and Windows (`x64`). Install it from any of the
channels below, or build from source (see [Building](#building)).

**Homebrew:**

```bash
brew install edudar-dev/covane/covane
```

**npm:**

```bash
npm install -g @edudar.dev/covane
```

**PyPI** (with `uv` or `pip`):

```bash
uv tool install covane
```

**Installer script** (puts `covane` in `~/.local/bin` after checking the OS, architecture,
and SHA-256):

```bash
curl -fsSL https://covane.edudar.dev/install.sh | sh
```

`--version <X.Y.Z>` (or `COVANE_VERSION`) picks a release, 0.4.0 or later, and
`--dir <folder>` (or `COVANE_INSTALL_DIR`) another folder; pass options after
`| sh -s --`.

**Release archive:** each release on GitHub includes `covane-X.Y.Z.artifactbundle.zip`
(with `.sha256`), as well as `covane-X.Y.Z-macos-arm64.tar.gz`,
`covane-X.Y.Z-macos-x64.tar.gz`, `covane-X.Y.Z-linux-x64.tar.gz`,
`covane-X.Y.Z-linux-arm64.tar.gz`, and `covane-X.Y.Z-windows-x64.zip` (with
`SHA256SUMS.txt`):

```bash
shasum -a 256 -c covane-0.8.0.artifactbundle.zip.sha256
```

```bash
unzip covane-0.8.0.artifactbundle.zip
```

```bash
covane-0.8.0.artifactbundle/covane-0.8.0-macos/bin/covane
```

## Use in CI

### GitHub Actions

Set your repository's GitHub Pages source to **GitHub Actions** and store run history on
a `covane-data` branch (or another Git ref via `pages-ref`). Add `edudar-dev/covane@v0.13.0`
to your `test` job (keeping `contents: read`) and call
`edudar-dev/covane/.github/workflows/publish.yml@v0.13.0` on pushes to `main`:

```yaml
jobs:
  test:
    runs-on: xcode-27
    permissions:
      contents: read
    steps:
      - uses: actions/checkout@v7
      - name: Tests
        id: tests
        run: |
          mkdir -p build/results
          swift test --parallel --enable-code-coverage --xunit-output build/results/tests.xml
      - name: Coverage report
        if: ${{ !cancelled() }}
        uses: edudar-dev/covane@v0.13.0
        with:
          junit: build/results
          tests-outcome: ${{ steps.tests.outcome }}

  publish:
    needs: test
    if: ${{ !cancelled() && github.event_name == 'push' && github.ref == 'refs/heads/main' }}
    permissions:
      contents: write
      pages: write
      id-token: write
    uses: edudar-dev/covane/.github/workflows/publish.yml@v0.13.0
```

`edudar-dev/covane@v0.13.0` installs `covane` matching the Action tag unless it is already
on `PATH` (use `edudar-dev/covane/scripts/setup@v0.13.0` earlier if you run `covane time` or
`covane record`), writes `$GITHUB_STEP_SUMMARY`, and uploads the `covane-report` bundle.
`id: tests`, `if: ${{ !cancelled() }}`, and `tests-outcome: ${{ steps.tests.outcome }}`
publish failing runs with their JUnit results and CI run link; to publish passing runs
only, omit `id: tests`, `if: ${{ !cancelled() }}`, and `tests-outcome` on the report step
and drop `!cancelled() &&` from the `publish` job's `if:` so it runs only when `test`
succeeds. Optional inputs: `export`, `package-path`, `sources`, `junit`, `test-timing`,
`title` (default repository name), `pages-ref` (default `covane-data`), `published`,
`remote`, `tests-outcome`, `artifact-name`, `upload-artifact`, and `version`.

`publish.yml` splits `publish` (`contents: write`) and `deploy` (`pages: write`,
`id-token: write`) internally. It accepts `artifact-name`, `pages-ref`, `remote`, `title`,
`version`, and `deploy`. `swift test` fails if the results folder is missing, and XCTest
targets also need `--parallel` or their XML is not written.

### Turnkey SwiftPM workflow

For a standard SwiftPM package, call `edudar-dev/covane/.github/workflows/swift.yml@v0.13.0`
in a 5-line `.github/workflows/ci.yml`:

```yaml
on: { push: { branches: [main] }, pull_request: {} }
jobs:
  ci:
    uses: edudar-dev/covane/.github/workflows/swift.yml@v0.13.0
    permissions: { contents: write, pages: write, id-token: write }
```

`test` runs with `contents: read`, builds tests, times `swift test` with `covane time`,
and generates the report; `publish` and `deploy` run only on pushes to the default branch.
Optional inputs: `runs-on` (default `xcode-27`), `swift-version`, `package-path`, `title`,
`test-args`, `pages-ref` (default `covane-data`), `publish-on-failure` (default `true`),
and `version`.

### Classic `gh-pages` and cloud storage

`.github/workflows/publish.yml` (GitHub Actions Pages) and `edudar-dev/covane/scripts/publish`
(`scripts/publish/action.yml`, for Classic `gh-pages` and cloud storage) are mutually
exclusive: use one or the other, not both. GitHub checks caller permissions against every
job in a reusable workflow even when `deploy: false` skips deployment. To publish to a
`gh-pages` branch or cloud object storage (`s3://`, `gs://`, `wasbs://`, R2) without
`pages: write` or `id-token: write`, use `edudar-dev/covane/scripts/publish@v0.13.0`
(accepts `artifact-name`, `pages-ref`, `output`, `remote`, `title`, and `version`):

```yaml
  # Classic gh-pages branch:
  publish:
    needs: test
    if: ${{ !cancelled() && github.event_name == 'push' && github.ref == 'refs/heads/main' }}
    runs-on: ubuntu-24.04
    permissions: { contents: write }
    concurrency: { group: covane-data, cancel-in-progress: false }
    steps:
      - uses: actions/checkout@v7
      - uses: edudar-dev/covane/scripts/publish@v0.13.0
        with:
          pages-ref: gh-pages
```

For cloud object storage (such as AWS S3 via OIDC), grant `id-token: write`, authenticate
with the cloud provider, and pass `output` (set `published: s3://...` in `edudar-dev/covane`
during `test` as well so baseline lookup reads from the same bucket):

```yaml
  publish:
    needs: test
    if: ${{ !cancelled() && github.event_name == 'push' && github.ref == 'refs/heads/main' }}
    runs-on: ubuntu-24.04
    permissions: { contents: read, id-token: write }
    concurrency: { group: covane-publish, cancel-in-progress: false }
    steps:
      - uses: actions/checkout@v7
      - uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: ${{ secrets.AWS_ROLE_ARN }}
          aws-region: us-east-1
      - uses: edudar-dev/covane/scripts/publish@v0.13.0
        with:
          output: s3://my-coverage-bucket/covane
```

### Raw CLI (advanced and non-GitHub CI)

On non-GitHub runners or custom setups, call `covane` and `covane publish` directly.
When `--run-url` is omitted, `covane publish` and `covane unavailable` infer it from
GitHub Actions (`GITHUB_SERVER_URL`, `GITHUB_REPOSITORY`, `GITHUB_RUN_ID`) and GitLab CI
(`CI_JOB_URL`):

```bash
covane --output build/site --junit unit=build/results --title "Kit" \
  --pages-ref covane-data --summary build/summary.md
covane publish --site build/site --pages-ref covane-data --output build/pages \
  --title "Kit" --tests-outcome success --report-outcome success \
  --junit unit=build/results
```

Covane's own workflow, [.github/workflows/ci.yml](.github/workflows/ci.yml), builds from
the commit under test and also publishes failed runs. Design: D9 in
[docs/spec/publishing-and-ci.md](docs/spec/publishing-and-ci.md#covanes-own-ci).

### App with a nested package and smoke test

When an app repository keeps its core in a nested SwiftPM package (such as `AppKit/`) and
verifies the built app with a separate smoke test, run `covane` from the repository root
with `--package-path`:

```yaml
- name: Package tests
  id: tests
  run: |
    mkdir -p build/report/unit build/report/smoke
    swift test --parallel --enable-code-coverage \
      --xunit-output build/report/unit/tests.xml --package-path AppKit

- name: Smoke test
  id: smoke
  continue-on-error: true
  run: |
    covane record --output build/report/smoke/launch.xml \
      --suite smoke --name "App launch" \
      -- "$APP/Contents/MacOS/MyApp" --smoke-test

- name: Test report
  id: report
  if: ${{ !cancelled() && steps.tests.outcome == 'success' }}
  run: |
    covane --package-path AppKit --output build/report/site \
      --junit unit=build/report/unit --junit smoke=build/report/smoke \
      --title "MyApp" --pages-branch gh-pages --summary "$GITHUB_STEP_SUMMARY"
```

Coverage stays scoped to unit tests so startup paths in the smoke test do not inflate line
coverage. With `continue-on-error: true` on the smoke step, a failing smoke test still
publishes valid unit coverage alongside the red `smoke` group on `tests.html` and in the
History `Tests` column (add a final `if: ${{ steps.smoke.outcome == 'failure' }}` step
after uploading artifacts if a smoke failure should still fail the job). Pass
`steps.tests.outcome` to `covane publish --tests-outcome` and upload `build/report/unit`
and `build/report/smoke` for no-data runs when unit tests fail.

If unit tests span multiple targets (such as an Xcode app test target alongside
`AppKit/Sources`), merge their raw profiles with `xcrun llvm-profdata merge`, export them
together with `xcrun llvm-cov export` passing `-object` for each test binary, and pass
`--export` with repeatable `--sources`:

```bash
covane --export coverage.json --output build/report/site \
  --sources AppKit/Sources --sources MyApp=MyApp \
  --junit unit=build/report/unit --junit smoke=build/report/smoke
```

### CLI with smoke tests

For a CLI tool tested with both unit tests and end-to-end command invocations, wrap each
smoke check with `covane record` into one folder and pass repeatable `--junit` groups:

```yaml
- name: Unit tests
  id: tests
  run: |
    mkdir -p build/results/unit build/results/smoke
    swift test --enable-code-coverage --xunit-output build/results/unit/tests.xml

- name: Smoke tests
  continue-on-error: true
  run: |
    covane record --output build/results/smoke/help.xml \
      --suite smoke --name "Prints help" -- .build/debug/mycli --help
    covane record --output build/results/smoke/version.xml \
      --suite smoke --name "Prints version" -- .build/debug/mycli --version

- name: Report
  if: ${{ !cancelled() && steps.tests.outcome == 'success' }}
  run: |
    covane --output build/site \
      --junit unit=build/results/unit --junit smoke=build/results/smoke \
      --title "mycli" --pages-branch gh-pages --summary "$GITHUB_STEP_SUMMARY"
```

All `.xml` files in `build/results/smoke` merge under the `smoke` group, keeping coverage
unit-only while tracking smoke pass/fail status across runs. The Tests page
omits aggregate runtime when only individual case timings are available.

To show actual runtime, use Covane's built-in timer after building the tests:

```bash
swift build --build-tests --enable-code-coverage
covane time --output build/results/timing.json --group unit -- \
  swift test --skip-build --enable-code-coverage --xunit-output build/results/tests.xml
covane --output build/site --junit unit=build/results \
  --test-timing build/results/timing.json
```

`covane time` streams the command's output, records its elapsed interval on success or
failure, and returns its exit status. The timer includes command startup and shutdown.
Omit `--group` to record only the whole-run interval. Compile the tests before starting
the timer so build time stays outside the measurement.

Runners that already measure elapsed time can supply the same JSON directly:

```json
{"elapsedSeconds":42.7,"groups":[{"label":"unit","elapsedSeconds":42.7}]}
```

The All groups summary uses `elapsedSeconds`; each named group uses its matching
measurement. Both fields are optional. Omit or set `label` to null for unlabelled JUnit
inputs. Supply a whole-run interval separately when groups overlap or run sequentially.
Covane shows **Elapsed test time** and compares it only with measured baselines. The
interval includes runner startup and shutdown. A missing timing file is noted and leaves
runtime unavailable, including when tests never started. Individual JUnit timers can
include wait time and overlap, so they cannot supply aggregate runtime.

For a Rust CLI using `cargo-llvm-cov` and `cargo-nextest` (with `[profile.ci.junit]` set in
`.config/nextest.toml`), run the tests first and export coverage second. A single
`cargo llvm-cov nextest --json` stops at a failing test without writing the export.

```bash
cargo llvm-cov clean --workspace
cargo llvm-cov nextest --offline --locked --profile ci --no-report
```

Then run these even when the tests failed (in GitHub Actions, as a separate step with
`if: ${{ !cancelled() }}`), so the first step still reports the failure:

```bash
cargo llvm-cov report --json --output-path coverage.json
mkdir -p build/results/unit
find target -name junit.xml -exec cp {} build/results/unit/tests.xml \;
covane --export coverage.json --sources src --output build/site \
  --junit unit=build/results/unit --junit smoke=build/results/smoke \
  --title "mycli" --pages-branch gh-pages
```

Top-level files under `src/` (such as `main.rs`) render as plain file rows, while
subdirectories (such as `providers/`) stay expandable.

## Usage

In a SwiftPM package, run the tests with coverage, then Covane:

```bash
mkdir -p build/results
swift test --enable-code-coverage --xunit-output build/results/tests.xml
```

```bash
covane --output build/site --junit unit=build/results --summary build/summary.md
```

Other projects, and SwiftPM builds with their own `--scratch-path` or configuration, make
the export with `llvm-cov` and name it. For a clang program built with
`-fprofile-instr-generate -fcoverage-mapping`, after a run that wrote `default.profraw`
(add `-object <binary>` for each further one):

```bash
xcrun llvm-profdata merge default.profraw -o default.profdata
xcrun llvm-cov export ./tests -instr-profile=default.profdata -skip-functions > coverage.json
```

```bash
covane --export coverage.json --sources src --output build/site
```

Options:

- `--export <file>`: the `llvm-cov export` JSON (format version 2 or 3). Without it, Covane
  makes one for the SwiftPM package in the current folder (or `--package-path`) from its
  last `swift test --enable-code-coverage`, ignoring (with a note) bundles of removed or
  renamed test targets; if `default.profdata` is missing after a failed test run but
  `*.profraw` files exist, Covane merges them into a temporary folder automatically, notes
  the recovery on stderr, and marks the run as having incomplete coverage. It fails if no
  profile exists or a test target's bundle is missing. Pass `--export` for builds with
  their own `--scratch-path` or configuration. Not together with `--package-path`.
- `--save-export <file>`: when generating an export from SwiftPM (without `--export`),
  also write the raw `llvm-cov export` JSON to `<file>`, creating parent folders as
  needed. Not together with `--export`.
- `--coverage-status complete|incomplete`: declares whether an `--export` file came from
  a complete run (the default) or from raw profiles recovered after a test failure
  (`incompleteCoverage: true`). Only valid with `--export`.
- `--package-path <folder>`: inspect a SwiftPM package in another folder instead of the
  current one (passes `--package-path` to `swift package`, `swift build` and
  `swift test`, and defaults `--sources` to `<folder>/Sources`). Not together with
  `--export`.
- `--sources <[label=]folder>`: the folder whose files are reported, repeatable; defaults
  to `<package-path>/Sources` when `--package-path` is given or `Sources` otherwise.
  Without a label, pages are named relative to `<folder>` and the first subfolder is the
  module; with `<label>=<folder>`, every file in `<folder>` belongs to module `<label>`.
  Files in the export from elsewhere (tests, generated code) are left out, with a note on
  stderr saying how many. The command fails if roots overlap, relative paths collide, or
  no file is inside any root.
- `--output <folder>`: where the site goes. Files already there are overwritten, never
  deleted.
- `--summary <file>`: write the Markdown summary there: totals and a table of modules,
  with the same coverage, missed and count columns for lines and, if counted, regions.
  If the report can't be built (say the export is missing), the summary says that
  coverage is unavailable and why, with the counts of any JUnit results that can be read,
  and the command still fails.
- `--title <text>`: the project's name, in every page's heading and title. Defaults to
  `Coverage`.
- `--commit <sha>`: the commit in the headline, the summary and `totals.json`. Without
  it, the first 7 characters of `git rev-parse HEAD` in the folder you run in, even with
  uncommitted changes.
- `--subject <text>`: the commit's first message line, shown beside it and recorded for
  `covane history`. Without it, HEAD's, whatever `--commit` names. Where git can't read
  HEAD (outside a checkout, before the first commit, without `git`), whichever wasn't
  given is left out, with a note on stderr saying why.
- `--baseline <totals.json>`: the `totals.json` of an earlier run. The coverage table
  gets Change columns for lines and regions (percentage points per module and file,
  `new` for those the earlier run lacked). The summary shows line coverage, missed
  lines and files, with baseline changes and new-file counts; region coverage and missed
  regions join them, and branch and condition coverage appear when recorded. The line
  and region figures include sparklines from published runs (or the named baseline)
  through the current run. A run without data breaks the line.
  The Markdown summary also shows the line and region totals' and modules' changes.
  The command fails if the file can't be read or isn't a version this Covane reads.
- `--pages-ref <name|ref>` / `--pages-branch <name|ref>`: instead of a file, compare with
  the newest run that has coverage published under `tests/<commit>/totals.json` on that
  Git ref of the repository you run in. `--pages-ref` and `--pages-branch` are aliases:
  bare names (such as `covane-data` or `gh-pages`) resolve to `refs/heads/<name>`, while
  full `refs/...` names (such as `refs/covane/pages`) are used as given. Covane fetches
  the ref from `--remote` (default `origin`) with `git`. If fetching or listing the ref
  fails, or if discovered runs exist but none can be read, a redacted note on stderr says
  so, the Coverage page shows a generic notice banner, the Markdown summary includes a
  generic `Note:`, and the report is built without deltas. If the ref has no runs yet or
  no run with coverage, or if individual runs are skipped while others decode, Covane
  prints a stderr note without showing the notice banner (and still computes deltas from
  any remaining valid runs). Not together with `--baseline` or `--published`. These
  reports include a History tab pointing to the published runs folder; standalone reports
  omit it.
- `--remote <name>`: Git remote to fetch from (and push to in `covane publish`),
  defaulting to `origin`. Only valid when `--pages-ref` or `--pages-branch` is set.
- `--published <folder|url>`: instead of a Git ref or `--baseline`, discover the newest
  run with coverage from a local directory or a cloud object-storage prefix (using the same
  path and URL formats as `covane publish --output`). Failures follow the same stderr
  note, notice banner, and summary note behaviour and build without deltas; these reports
  also include the History tab. Not together with `--baseline`, `--pages-ref`, or
  `--pages-branch`.
- `--test-timing <file.json>`: runner-measured elapsed seconds for the run and its groups,
  repeatable, as shown above. Multiple files merge groups in order (rejecting duplicate
  labels) and omit the run-level elapsed duration because separate intervals may overlap
  or have gaps. Also accepted by `unavailable` and `publish` for no-data reports.
- `--junit <[label=]file|folder>`: JUnit XML test results, as files or folders of them. A
  folder stands for every `.xml` file directly in it (not in its subfolders), in name
  order; a missing folder, or one without such files, fails the command. An optional
  label (`--junit unit=tests.xml`) groups files; repeated labels merge, and unlabelled
  files share one group. Label both Swift framework XML files `unit` to combine them;
  use separate labels for separate test sets. Every supplied case counts: passing the
  same results under two labels counts them twice. The Tests page adds group tabs and
  summaries, failures first, a failed-only filter and search. Group counts are recorded in
  `totals.json`. Covane writes
  `tests.html` from them, with failures first and every suite folding out its cases,
  and a Tests tab links it. `swift test --xunit-output build/results/tests.xml`
  writes `tests-swift-testing.xml` for Swift Testing; XCTest's `tests.xml` was only seen
  with `--parallel` too. Passing the folder takes whichever exist. Optional `covane.*`
  `<testcase><properties>` entries render inline details on the Tests page (see
  [docs/spec/tests-and-history.md](docs/spec/tests-and-history.md#test-metadata-covane-junit-properties)).
- `--tests <n> --failed <n> --skipped <n>`: record test counts in the summary without a
  results page (all three or none). Not together with `--junit`.

The export and the sources must come from the same checkout: the command fails, naming
the file, if a source file is shorter than its coverage reaches.

Besides the pages, every run writes `totals.json` beside `index.html`: the commit, the
build date, test counts, and covered and total lines (and regions, branches and
conditions, when the export has them) per module and file, for comparing runs. The
format is in
[docs/spec/coverage-and-data.md](docs/spec/coverage-and-data.md#run-totals-totalsjson)
(D5).

### Personalise a report

Covane reads optional settings from `.covane.json` in the working directory:

```json
{
  "hue": 320,
  "coverageThresholds": {"high": 90, "medium": 75},
  "light": {"page": "#fffafa", "link": "#651a60"},
  "dark": {"page": "#181018"},
  "icon": "assets/project.svg"
}
```

The hue (0 inclusive to 360 exclusive) sets the OKLCH palette in both themes.
Override any `page`, `surface`, `code`, `text` or `link` colour in either theme with
`#RRGGBB`; these five must provide enough contrast.

The coverage, change and series colours are set the same way, for example
`"light": {"high": "#0b6b50"}`:

- `high`, `partial` and `low`: the coverage tiers (`partial` is the medium one), in their
  numbers and bars alike. The pass and fail marks on the Tests page follow them.
- `increase` and `decrease`: changes since a baseline or earlier run, for the better and
  the worse. They follow `high` and `low` unless set.
- `lines`, `regions`, `branches` and `conditions`: each metric's line in the History chart
  and the Coverage page's sparklines.

Badges keep their fixed colours, so a badge looks the same everywhere.

On a clearly tinted `page`, such as light yellow or dark green, the coverage tiers are
shifted within their green, amber and red families to stand apart from it, with numbers
and bars still readable. A tier colour you set is used as it is.

The series lines are violet (lines), pink (regions) and cyan (branches). Where one of
these comes too near your theme's page, link, text, coverage or series colours, also as
colour-blind readers see them, Covane picks another from a short list for the series you
left unset in that theme. The same settings always give the same colours. If no choice
keeps a series your runs record apart, a `covane: warning:` line names it, so you can set
that colour yourself.

A colour in this list that is too faint on the page, or too like another that means
something else, is reported as a `covane: warning:` line and the report is still built.

`covane colors` prints the colours a report would get, including those Covane chooses.
Run it where you build the report, with the same branding options; it takes no others.
It prints a block for `.covane.json`. With no settings of your own, that is:

```json
{
  "light": {
    "branches": "#088298",
    "lines": "#6a4fc0",
    "regions": "#c84b9b"
  },
  "dark": {
    "branches": "#3dd2f1",
    "lines": "#8f7ae6",
    "regions": "#e06aae"
  }
}
```

Paste its `hue`, `light` and `dark` in place of those in your file, keep the other keys,
then edit what you like. Don't redirect the command into `.covane.json`: the shell empties
the file before Covane reads it. Pasted unchanged, the block keeps the report's colours.

The block holds the colours you set, the series colours and, on a tinted dark page, the
tier colours. The other colours stay as they are without being named. Tier colours fitted
to a tinted light page differ between numbers and bars, so `covane: note:` lines name both
instead.

A colour in the block is one you set from then on: Covane no longer chooses it when you
change the page, and checks it as it checks your others, without the colour-blind
simulation. So the warnings can change once you paste it, though the colours are the same:
one about a series colour Covane chose may go away or be reworded, and a pasted colour that
is close to another may be named for the first time, such as a tier close to the link.

The command's warnings are those of a build, except that every series counts as recorded,
so one may name Branches that your runs don't have.

Set `coverageThresholds.high` and `coverageThresholds.medium` to whole percentages
with `0 <= medium < high <= 100`. Defaults are 90 and 75. High coverage is green,
medium coverage is amber, and coverage below medium is red. These boundaries apply
to all coverage metrics and the index legend.
The UTF-8 SVG icon path is relative to the settings file. Its SVG namespace is
required. It becomes the masthead icon and embedded favicon.

`--config <file>` selects another settings file. `--hue <degrees>`, `--icon <file.svg>`
(relative to the working directory) and `--light-<role>` or `--dark-<role>`, for any colour
above (such as `--light-link` or `--dark-high`), override individual settings. Missing
explicit files and invalid values stop the command. The same options apply to pages generated by
`history`, `unavailable` and `publish`; build and publish with the same settings. Defaults
are slate blue and Covane's logo.

### Recording commands

Commands that do not emit JUnit XML (smoke tests, entitlement checks, custom scripts)
can be wrapped with `covane record`:

```bash
covane record --output build/smoke/launch.xml \
  --suite smoke --name "App launch" \
  -- ./build/MyApp --smoke-test
```

`covane record` streams stdout and stderr live while buffering them, measures elapsed
time, writes a single-case JUnit XML file (recording failure details and captured output
on non-zero exit), and exits with the wrapped command's own exit code. `--classname
<name>` overrides the `<testcase>` `classname` attribute; `--` separates `covane record`
options from the wrapped command and its arguments. Multiple recorded files in one folder
merge automatically under `--junit smoke=build/smoke`.

### History

For a site that keeps one folder per commit (`tests/<commit>/`, each holding a run's
output), `covane history` writes the page above them:

```bash
covane history --runs site/tests --output site/tests/index.html --title "Kit"
```

The History page stays open and charts coverage over time without scripts; with them,
dates show in the viewer's time zone rather than UTC. Pointing at a dot in the chart names
its commit, value and message; a run without data is a grey dot at the value before it, or
at 0% when nothing was measured before. With scripts, a flag above the chart marks each run
whose line coverage moved by 1 point or more; pointing at it shows the commit message and
selecting it shows the run's row. Clicking a metric in the legend hides or shows its
line, and the chart rescales to the lines shown. It lists every commit with its subject,
line coverage, changes and date, newest first. Region, branch and condition columns appear
when recorded (phones keep lines and regions); runs without data show their reason. It reads each folder's `totals.json`
and writes `report.css` beside the page. The command fails, naming the folder, if the runs
folder holds no run or a `totals.json` is missing, unreadable or of another format
version. Design: D7 in
[docs/spec/tests-and-history.md](docs/spec/tests-and-history.md#history-covane-history).

### Runs without coverage

When the tests fail there is no profile data. `covane unavailable` still writes a folder
CI can publish for that commit:

```bash
covane unavailable --output site/tests/abc1234 --reason "Package tests failed" \
  --commit abc1234 --subject "Fix sorting" --title "Kit" \
  --run-url https://example.com/ci/runs/123 --junit unit=tests.xml
```

It writes `index.html` saying that coverage is not available and why, `tests.html`,
`report.css` and a `totals.json` carrying the reason. `covane history` lists the commit
with the reason in place of coverage; `--baseline` refuses such a file. Both
`unavailable` and `publish` accept `--run-url <https-url>` for the CI link and repeated
`--junit <[label=]file|folder>` for available test results. Since the tests may have
stopped before writing any, a missing folder, or one without `.xml` files, is only noted
on stderr; a path that doesn't end in `.xml` and doesn't exist counts as such a folder.
A missing `.xml` file or malformed XML still fails the command.
The Tests page shows an empty state when no results exist.
Published no-data pages link to the latest retained run with coverage, or say that no
earlier run has data. Design: D8 in
[docs/spec/coverage-and-data.md](docs/spec/coverage-and-data.md#unavailable-runs).

### Publishing

`covane publish` updates a published site with one folder per commit (`tests/<commit>/`),
targeting a Git ref (`--pages-ref` / `--pages-branch`), a local or cloud destination
(`--output`), or both:

```bash
covane publish --site build/site --pages-ref covane-data --output build/pages \
  --title "Kit" --tests-outcome success --report-outcome success \
  --run-url https://example.com/ci/runs/123 --junit unit=build/tests.xml
```

- At least one of `--pages-ref`, `--pages-branch`, or `--output` is required (or
  `--bundle <folder>`, which reads `meta.json` and `site/` from a report bundle produced
  by `action.yml`; explicit CLI flags override bundle values).
- The site goes to `tests/<first 7 characters of the commit>/`, replacing a folder
  already there. The commit and its subject come from the checkout (`git rev-parse HEAD`,
  `git log -1 --format=%s`) unless `--commit` and `--subject` say otherwise.
- `--tests-outcome` and `--report-outcome` are GitHub Actions' step outcomes (`success`,
  `failure`, `skipped`, `cancelled`; default `success`). When the tests failed but the
  report succeeded, `--site` is published as usual. When the tests did not run or the
  report was not built, `--site` is not read (it need not exist) and the commit gets the
  unavailable page instead, saying "The package tests failed", "The package tests did not
  run" or "The coverage report could not be built".
- `--run-url` supplies the no-data page's CI link. Repeated `--junit` inputs preserve
  available test results when publishing a no-data run; a named `.xml` file must exist,
  so pass a folder when the tests may not have written it.
- It rebuilds `tests/index.html` (the history above), writes a root `index.html` that
  redirects directly to the newest run, the badges (see
  [Coverage badge](#coverage-badge)) and `.nojekyll`. Only the newest
  `--runs-to-keep` runs by date (default 100) are kept; a `totals.json` that can't be read
  stops the command, naming its folder.
- **Git ref (`--pages-ref` / `--pages-branch`, `--remote`):** the ref is fetched from
  `--remote` (default `origin`), and created as an orphan commit if it doesn't exist yet.
  The work happens in a temporary git worktree that is removed afterwards, so your working
  tree and branch are untouched. When both `GIT_AUTHOR_NAME` and `GIT_AUTHOR_EMAIL` are
  non-empty in the environment, they set the commit author; otherwise Covane uses CI
  provider defaults (`github-actions[bot]` on GitHub Actions,
  `GITLAB_USER_NAME`/`GITLAB_USER_EMAIL` or `GitLab CI` on GitLab CI), local `git config`,
  or `Covane <covane@covane.edudar.dev>`. The commit message is `Publish <commit>:
  <subject>`, pushed to `--remote`. If the push is rejected because another run pushed
  first, the command starts again from the ref's new tip and tries once more. It prints
  "Nothing changed" and exits 0 when the ref already has this content.
- **Directory or cloud URL (`--output <folder|url>`):** writes the assembled site to a
  local directory (such as `build/pages` for `actions/upload-pages-artifact`) or syncs it
  to cloud object storage using `aws`, `gcloud`, or `az` on `PATH` (with retries on
  transient errors and secret redaction in diagnostics):
  - **AWS S3:** `s3://<bucket>[/prefix]`, virtual-hosted
    `https://<bucket>.s3[.<region>].amazonaws.com[/prefix]`, or path-style
    `https://s3[.<region>].amazonaws.com/<bucket>[/prefix]` (`aws s3`).
  - **Cloudflare R2:** `https://<account>.r2.cloudflarestorage.com/<bucket>[/prefix]` (`aws s3`
    with `--endpoint-url`).
  - **GCP Cloud Storage:** `gs://<bucket>[/prefix]` or
    `https://storage.googleapis.com/<bucket>[/prefix]` (`gcloud storage`).
  - **Azure Blob Storage:** `wasbs://<container>@<account>.blob.core.<suffix>[/prefix]` or
    `https://<account>.blob.core.<suffix>/<container>[/prefix]` (`az storage blob`). For
    Azure CLI authentication, set `AZURE_STORAGE_AUTH_MODE=login` (for Entra ID / OIDC)
    or one of `AZURE_STORAGE_CONNECTION_STRING`, `AZURE_STORAGE_KEY`, or
    `AZURE_STORAGE_SAS_TOKEN`.

Design: D9 in
[docs/spec/publishing-and-ci.md](docs/spec/publishing-and-ci.md#covane-publish).

### Coverage badge

`covane publish` writes badges at the root of what it publishes, each a small version of
the report's masthead with Covane's logo:

- `badge.svg`: line and region coverage side by side, each with its own colour.
- `badge-lines.svg`: "line coverage" and the line percentage.
- `badge-regions.svg`: "region coverage" and the region percentage.

They show the newest run that has coverage, each percentage in the report's dark theme tier
colour (your `coverageThresholds` apply), or a grey "no data" when that run lacks the metric
or no kept run has coverage. Custom colours and icons do not change them. Put one in your
README, linked to the report, replacing `<owner>` and `<repo>`; these use the combined badge,
and the other two work the same way.

With GitHub Pages:

```markdown
[![coverage](https://<owner>.github.io/<repo>/badge.svg)](https://<owner>.github.io/<repo>/)
```

From the `covane-data` branch of a public repository (or `gh-pages`), without Pages. Link
to the report where you host it, or else to the branch:

```markdown
[![coverage](https://raw.githubusercontent.com/<owner>/<repo>/covane-data/badge.svg)](https://github.com/<owner>/<repo>/tree/covane-data)
```

From a cloud bucket, using its public URL:

```markdown
[![coverage](https://<bucket-url>/badge.svg)](https://<bucket-url>/index.html)
```

The bucket (or container) has to let anyone read the badge, or the README shows a broken
image; Covane does not change access settings. Every publish to a bucket, with or without a
Git ref, uploads the badges as `image/svg+xml` with `Cache-Control: max-age=300`. Hosts and
GitHub cache images, so a new value can take a few minutes to show.

`covane --help` (or `-h`) prints the usage and the other commands; each command takes it
too. Exit status: 0 on success and for help, 64 for bad arguments, 1 for anything else.

Why the report looks and counts the way it does: [docs/DECISIONS.md](docs/DECISIONS.md)
and [docs/spec/](docs/spec/README.md).

## Building

Building needs Swift 6:

```bash
swift build -c release
```

```bash
swift test
```

The website Worker in `site/` has its own tests. CI runs them in the Packaging job; to run
them locally:

```bash
node --test site/worker.test.mjs
```

Browser verification for generated reports (Playwright checks, real-report localhost smoke
pass, WebKit pass, and container pixel comparisons) lives in
[Tests/ReportBrowser/README.md](Tests/ReportBrowser/README.md). `swift test` remains
independent of Node.

CI also checks `packaging.toml` and smoke-tests the packages with
[cli-pack](https://github.com/edudar-dev/cli-pack) `v1.1.2`.

Covane reports on itself: the macOS CI job builds Covane from the commit under test,
records coverage and JUnit XML, builds the site with that build (the baseline comes from
`--pages-branch covane-data`) and uploads it as the `test-report` artifact. The results
folder is passed under the `unit` label. A separate `test-results` artifact preserves XML
for failed/no-data runs; publishing passes those results and the Actions run URL.
Pushes to `main` run a `publish` job on `ubuntu-latest` that calls `covane publish
--pages-branch covane-data --output build/pages`, updating history on `covane-data` and
uploading `build/pages` via `actions/upload-pages-artifact@v3`, followed by a `deploy` job
that publishes to GitHub Pages (`https://edudar-dev.github.io/covane/tests/`) via
`actions/deploy-pages@v4`. To build the report locally, from the repository root:

```bash
swift build -c release --product covane
mkdir -p build/results
swift test --enable-code-coverage --xunit-output build/results/tests.xml
```

```bash
.build/release/covane --output build/site --junit unit=build/results --title "covane" \
  --pages-branch covane-data --summary build/summary.md
```

Without a `covane-data` branch on `origin` the report is built without a change column.

## Releasing

Push a tag `vX.Y.Z` on `main`. The release workflow lints, tests, builds per-target
binaries with `scripts/release/build-release-binary.sh`, builds archives and the SwiftPM
bundle with `scripts/release/package-archives.sh` and `scripts/release/package-release.sh`,
and publishes them
with `SHA256SUMS.txt`, `release-meta.json`, `install.sh`, and `install.ps1`. The scripts
run locally too. Running the workflow by hand builds all of this and publishes nothing.

After the release, publish it to the other channels. One command runs npm, PyPI and
Homebrew in that order and stops at the first failure; it takes `--only <channel>`,
`--skip-npm`, `--skip-pypi`, `--skip-homebrew` and `--dry-run`:

```bash
uvx --from git+https://github.com/edudar-dev/cli-pack@v1.1.2 cli-pack publish --from-release vX.Y.Z
```

Each channel also publishes on its own (`publish-homebrew`, `publish-npm`, `publish-pypi`):

```bash
uvx --from git+https://github.com/edudar-dev/cli-pack@v1.1.2 cli-pack publish-homebrew --from-release vX.Y.Z
uvx --from git+https://github.com/edudar-dev/cli-pack@v1.1.2 cli-pack publish-npm --from-release vX.Y.Z
uvx --from git+https://github.com/edudar-dev/cli-pack@v1.1.2 cli-pack publish-pypi --from-release vX.Y.Z
```

The release workflow can do this itself. Each channel's job runs only when its
repository variable is `true`:

- `PUBLISH_NPM`: after trusted publishing is set up on npmjs.com for this repository's
  `release.yml`.
- `PUBLISH_PYPI`: the same on pypi.org.
- `PUBLISH_HOMEBREW`: after adding the secret `HOMEBREW_TAP_TOKEN`, a token that may
  write to the tap's contents.

To publish an existing release from CI, run the Release workflow by hand with its tag and a
channel. It only rehearses until `dry_run` is turned off; publishing also needs the
channel's variable, and Homebrew takes only the latest release:

```bash
gh workflow run release.yml -f release_tag=vX.Y.Z -f channel=pypi -f dry_run=false
```

Design: D11 in [docs/DISTRIBUTION.md](docs/DISTRIBUTION.md#releases-and-channels).

## License

Apache 2.0; see [LICENSE](LICENSE).
