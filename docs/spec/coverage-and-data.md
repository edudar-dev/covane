# Coverage and Data

Contracts for generating and decoding `llvm-cov export` input, computing metrics,
recording `totals.json`, comparing against baselines, and handling runs without coverage
(D2, D5, D6, D8, D15).

## Generating an export

- When `--export` is omitted, `covane` generates the export for the SwiftPM package in the
  current directory, or in `--package-path <folder>` when specified (forwarding
  `--package-path` to `swift package`, `swift build`, and `swift test`). Combining
  `--package-path` with `--export` is a usage error (status `64`).
- The export command is `xcrun llvm-cov export -skip-functions` on macOS, or
  `llvm-cov export -skip-functions` directly on Linux and Windows, reading
  `default.profdata` beside `swift test --show-codecov-path`.
- When `default.profdata` is absent after a failing test run and `*.profraw` files exist
  in that folder, `covane` merges them with `llvm-profdata merge -sparse` (via `xcrun` on
  macOS) into a temporary directory without modifying `.build`, prints a recovery note on
  stderr, and sets `incompleteCoverage: true` in `totals.json`. `--save-export <file>`
  writes the generated export JSON (creating parent folders) and cannot be combined with
  `--export`. Runs using `--export` default to complete coverage unless
  `--coverage-status incomplete` is supplied (valid only with `--export`).
- Object binaries are resolved inside `swift build --show-bin-path` from test targets
  declared by `swift package describe`:
  - native SwiftPM `<target>.xctest` bundles or the combined `<package>PackageTests.xctest`
    bundle (a flat executable on Linux and Windows);
  - Swift 6.4 Swift Build test targets (`lib<target>.so`, `<target>.so`, `<target>.dll`,
    `<target>-test-runner`, or `<target>-test-runner.exe`).
- Unmatched `.xctest` bundles left over from removed or renamed targets are ignored with
  a note on stderr. On Linux and Windows, stale unmatched `.xctest` bundles do not block
  falling back to Swift Build test libraries.
- A missing profile, a missing declared test bundle, or a failing `swift` or `llvm-cov`
  command stops execution with that command's message and status `1`.
- `--sources` defaults to `<package-path>/Sources` when `--package-path` is given, or
  `Sources` otherwise. Non-SwiftPM projects and builds using custom `--scratch-path` or
  build configurations pass `--export`.

## Parsing `llvm-cov export` JSON

- Covane reads `llvm-cov export -format=text` format versions `2` and `3`.
- Each file supplies `segments` as 6-element tuples:
  `[line, column, count, hasCount, isRegionEntry, isGapRegion]`.
- Per line, matching LLVM's `LineCoverageStats`, the segments starting on that line plus
  the segment still open from the preceding line determine the line state:
  - **not code**: no executable count covers the line;
  - **covered**: hit count is greater than `0` with no zero-count region entry on the line;
  - **missed**: hit count is `0`;
  - **partly covered**: hit count is greater than `0`, and a region starting on the line
    has count `0`.
- A line's displayed hit count is the highest region count on that line.
- Column ranges with count `0` are preserved per line so source pages can highlight
  never-run segments within partly covered lines.
- Computed line counts match `llvm-cov show -format=text` line for line. Unit tests verify
  this parity against five files from real exports in `Tests/CovaneCoreTests/Fixtures`.

## Counts and metrics

- **Line totals** count distinct source lines (treating both covered and partly covered
  lines as covered). Because `llvm-cov` summaries sum lines per
  function (counting lines containing closures once per enclosing function), Covane's line
  totals match what its pages mark and can differ slightly from `llvm-cov report`.
- **Region counts** come directly from each file's `summary.regions`. A file without a
  summary or with zero regions has no region data.
- **Branch counts** come from each file's `branches` array. Each branch has two outcomes
  (true and false), each covered when its count is greater than `0`, so a decision adds
  `2` to the branch total.
- **Condition counts (MC/DC)** come from each file's `mcdc_records` array. Each flag in a
  record's condition array counts as one condition, covered when `true`.
- Project totals for lines, regions, branches, and conditions are summed across files.
- **Overflowed counters**: region counters clamped to `Int64.max` in the JSON are treated
  as covered, and their raw number is omitted on source pages.

## Source filtering and validation

- Only files inside configured `--sources` roots (repeatable as `[label=]<folder>`) are
  included in the report. Other files in the export (such as tests and generated code) are
  omitted, and the command prints the excluded file count on stderr.
- Overlapping sources folders, colliding relative paths across roots, or an export with no
  files under any sources root stops the command with status `1`.
- On macOS, `/private/tmp`, `/private/var`, and `/private/etc` match their `/tmp`,
  `/var`, and `/etc` spellings in either the export or `--sources`. Other symbolic links
  are not followed.
- A source file shorter than the highest line referenced by its segments stops the command
  and names the file, preventing coverage marks from landing on wrong lines.

## Run totals (`totals.json`)

- Written beside `index.html` on every run and not linked from any HTML page.
- Formatted as pretty-printed JSON with sorted keys so identical runs produce identical
  bytes.
- `formatVersion` is integer `1`. Readers accept only their matching version and reject
  others. `formatVersion` increments only when an existing field changes meaning or is
  removed; additive optional fields keep version `1`, and files lacking them remain
  readable.
- Fields:
  - `formatVersion`: `1`.
  - `commit`: commit identifier from `--commit`, else HEAD's first 7 characters.
  - `date`: build timestamp read by the CLI clock (ISO 8601 UTC to the second), or fixed
    by `SOURCE_DATE_EPOCH` (see
    [report-ui.md](report-ui.md#shared-header-commit-line-and-footer)).
  - `subject`: first message line of the commit from `--subject`, else HEAD's.
  - `tests`: optional `{ "total", "failed", "skipped" }`; omitted without test counts.
  - `testGroups`: optional array of per-group records (`label`, counts, optional
    `elapsedSeconds`; legacy `seconds` remains readable on input and is omitted in new
    output). See [tests-and-history.md](tests-and-history.md#junit-inputs-and-test-groups).
  - `elapsedTestSeconds`: optional whole-run elapsed test duration measured by
    `covane time` or `--test-timing`.
  - `hasTestsPage`: optional boolean recording whether `tests.html` exists beside the run,
    allowing History to link it without guessing from counts.
  - `lines`: `{ "covered", "total" }` using Covane's distinct-line counts.
  - `regions`, `branches`, `conditions`: optional `{ "covered", "total" }` on the run,
    each module, and each file; omitted when absent from the export.
  - `modules`: array ordered by module name, each with `name`, `lines`, optional metric
    objects, and `files` ordered by relative path (each with `path`, `lines`, and optional
    metric objects).
  - `unavailable`: optional reason string present only on runs without coverage; such runs
    set `lines` to `0` of `0` and `modules` to `[]`.
  - `incompleteCoverage`: optional boolean (`true`) present only when coverage was
    recovered from raw profiles after a test failure; complete runs omit it.

## Baselines

- **Explicit baseline (`--baseline <totals.json>`):** the CLI reads the file and passes
  it into `CovaneCore`.
  - Coverage deltas show percentage points to one decimal place with a sign (`+0.4`,
    `-1.2`), `0.0` when rounding to zero, or `new` when a module, file, or optional metric
    is absent from the baseline. The run's line total always exists in the baseline and is
    never `new`. Files present only in the baseline are omitted.
  - The Markdown summary appends `, +0.4 since the baseline` to line and region total
    lines and adds Change columns to its module table.
  - Sign carries the semantic meaning; colour echoes it using the tier/change tokens in
    [report-ui.md](report-ui.md#project-colours).
  - An unreadable file, invalid JSON, mismatched `formatVersion`, or a run marked
    `unavailable` or `incompleteCoverage` stops the command with status `1`.
- **Git-ref discovery (`--pages-ref <name|ref>` / alias `--pages-branch <name|ref>`):**
  selects the newest run by `date` under `tests/<commit>/totals.json` on the fetched
  remote ref that has complete coverage (neither `unavailable` nor `incompleteCoverage`).
  - Bare names resolve to `refs/heads/<name>`; `refs/...` values are used verbatim
    (`GitRef`).
  - The CLI runs `git fetch --quiet <remote> <fullRef>` (with `--remote` defaulting to
    `origin`) and inspects the fetched tip with `git ls-tree --full-tree` and `git show`
    so `tests/` is read from the ref root regardless of working directory. Local branches
    are never consulted.
  - `CovaneCore` chooses the baseline from decoded runs (`RunTotals.baseline(among:)`).
- **Published location discovery (`--published <folder|url>`):** discovers the baseline
  from a local directory or cloud object-storage prefix using the same
  `PublishDestination` parsing and cloud CLI backends as `covane publish --output` (see
  [publishing-and-ci.md](publishing-and-ci.md#covane-publish)).
- **Option conflicts:** passing more than one of `--baseline`, `--pages-branch`,
  `--pages-ref`, or `--published`, or passing `--remote` without `--pages-branch` or
  `--pages-ref`, exits with status `64`.
- **Optional discovery behaviour:** unlike `--baseline`, discovered baselines do not fail
  the command when unavailable or partially unreadable.
  - Problems print a `covane: note:` line on stderr scrubbed through
    `SecretRedactor.redact`.
  - Unreadable or mismatched-version run files are skipped while remaining valid runs
    still supply deltas.
  - An empty source, a source with no complete-coverage run, or partial skips alongside
    valid runs emit only the stderr note and leave `baselineNotice` unset.
  - When fetching or listing the source fails, or when discovered runs exist but none can
    be decoded, the CLI passes a fixed generic `baselineNotice` string to `CoverageSite`
    (rendered on `index.html` and as a `Note:` line in the Markdown summary) and builds
    without deltas.

## Unavailable runs

- Command signature:
  `covane unavailable --output <folder> --reason <text> [--title <text>] [--commit <sha>] [--subject <text>] [--run-url <https-url>] [--junit <[label=]file|folder>]... [--test-timing <file>]...`
- Outputs written to `<folder>`:
  - `index.html`: no-data layout (see [report-ui.md](report-ui.md#no-data-page)) with the
    HTML-escaped reason, failed test blocks if any, commit details, links, and shared
    tabs.
  - `tests.html`: grouped test results or an empty state.
  - `report.css`: the report stylesheet.
  - `totals.json`: `formatVersion` `1` with `unavailable` set, `lines` at `0` of `0`,
    `modules` empty, and any recorded `tests`, `testGroups`, and `hasTestsPage`.
- Both `unavailable` and `publish` accept `--run-url` (validating HTTP or HTTPS scheme)
  and labelled JUnit inputs. Published no-data pages link to the latest retained run with
  coverage, or state "No earlier run has data". Standalone no-data pages omit the History
  tab.
- **Failed report build summaries:** when a normal report run fails to build coverage, it
  still writes `--summary` containing the commit, "Coverage unavailable" with the error,
  and counts from any readable JUnit files (or `--tests` counts). Paths in the error are
  formatted relative to the working directory. Unreadable JUnit inputs emit a stderr note
  without replacing the primary error. Exit status remains `1`; argument errors (status
  `64`) write nothing.
- Runs with `unavailable` are never selected as baselines. On History, they display their
  reason across the coverage columns and link their folder; direct URLs open the no-data
  page, while the published site root redirects to the newest run with coverage (falling
  back to the newest run only when no retained run has coverage).
- Exit status is `64` for bad arguments and `1` for all other errors.
