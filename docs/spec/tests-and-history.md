# Tests and History

Contracts for JUnit test groups, timing capture, recording non-JUnit commands, the Tests
page, and `covane history` (D7, D10).

## JUnit inputs and test groups

- `--junit` accepts an optional label: `--junit <label>=<file|folder>`. The first `=`
  splits label and path; both sides must be nonempty.
- Files sharing the same label merge in first-seen group order; unlabelled files share one
  group. Flattened cases keep input order, and run-level counts aggregate across groups.
- A folder expands to `.xml` files directly inside it (non-recursive), sorted by name,
  each under that input's label.
- On a complete coverage report, a missing folder or a folder without `.xml` files fails
  with status `1`. On `unavailable` and `publish`, it emits a stderr note and continues;
  any missing path not ending in `.xml` is treated as a missing folder. A missing `.xml`
  file or malformed XML fails with status `1` on every command.
- `totals.json` records optional `testGroups` (label, counts, optional `elapsedSeconds`)
  and optional run-level `elapsedTestSeconds` (runner-measured intervals). Legacy group
  `seconds` sums remain readable on input, are omitted from new output, and are never
  compared with elapsed measurements (see
  [coverage-and-data.md](coverage-and-data.md#run-totals-totalsjson)).

## Timing input (`--test-timing`)

- `--test-timing <file>` is accepted (and repeatable) on report, `unavailable`, and
  `publish`.
- Expects JSON with optional run `elapsedSeconds` and optional `groups` entries (`label`,
  `elapsedSeconds`). Missing or `null` labels match unlabelled JUnit inputs.
- When multiple timing files are supplied, groups merge in argument order and run-level
  `elapsedSeconds` is omitted because separate intervals may overlap or have gaps. A
  single timing file keeps its run-level `elapsedSeconds`.
- Durations must be finite and nonnegative, with unique group labels across all supplied
  files.
- Complete reports reject unknown group labels. Unavailable reports retain timings only
  for groups with available JUnit files.
- A missing timing file emits a stderr note and skips that file; other read failures and
  malformed JSON stop the command with status `1`.

## Measuring runs (`covane time`)

- Command signature:
  `covane time --output <file.json> [--group <label>] -- <command> [args...]`
- Measures the wrapped command from start to finish with a monotonic clock and inherited
  standard I/O.
- Writes the timing JSON on normal or failing exits, mapping signal termination to
  `128 + signal`. With `--group`, records the interval for that group as well as the run;
  without it, records only the run interval.
- Writes an empty timing object before launching the child to clear stale measurements and
  validate the output path. Launch or write failures exit with status `1`.
- Compile test binaries before timing the test command so build time stays outside the
  measured interval.

## Recording non-JUnit commands (`covane record`)

- Command signature:
  `covane record --output <file.xml> --suite <name> --name <case> [--classname <name>] -- <command> [args...]`
- Wraps any non-JUnit command into a single-case JUnit XML file, streaming stdout and
  stderr live while buffering them, measuring elapsed time, recording failure details and
  captured output on non-zero exit, and exiting with the command's own exit code.
- Multiple XML files written into one folder merge automatically under
  `--junit <label>=<folder>`.

## Test metadata (`covane.*` JUnit properties)

- Direct `<properties><property name="..." value="..."/></properties>` children of a
  `<testcase>` are read in document order, preserving duplicate property names and exact
  `<label>` casing. Suite-level `<properties>` and `<properties>` nested inside other
  elements (such as `<failure>` or `<system-out>`) are ignored.
- Only `covane.*` properties are recognized; all other runner properties are ignored:
  - `covane.title` — optional heading and collapsed subline cue (first non-empty wins).
  - `covane.note` — optional summary paragraph (duplicates preserved in order).
  - `covane.detail.<label>` — ordered key/value entry rendered in a `<dl>`.
  - `covane.link.<label>` — link entry accepting `https://` URLs with a non-empty host
    and no whitespace or control characters only (other schemes and relative paths are
    dropped, D3).
- Labels and values are trimmed of surrounding whitespace; empty labels or values and
  unknown `covane.*` names are ignored. All output is HTML-escaped via
  `TemplateRenderer`, and no checkout paths may leak into output (D3).
- Cases without valid `covane.*` entries carry no metadata and render with no extra
  markup.
- **Inline disclosure:** cases with valid `covane.*` body metadata (`note`,
  `detail.*`, or `https://` `link.*`) render a native `<details class="case-details">`
  directly inside the row below the test name, with no boxed toggle button. The collapsed
  summary cue uses `covane.title` when present, falling back to the first detail label,
  then the first link label, then `Notes`. Cases with only `covane.title` (including when
  every supplied link is rejected) render a non-interactive `<p class="case-title">`
  subline in the same column without a disclosure toggle. Failed rows keep their
  `<a href="#failure-...">` link outside `<summary>` so jumping to a failure never toggles
  the disclosure. Expanded metadata stays aligned under the name column with a left rule,
  stacks `<dt>` above `<dd>` at `570 px` and below, and remains searchable without
  JavaScript changes.

## Tests page

- **Summary and rail:** leads with the combined summary pairing **Tests passed**
  (`passed/total`) and **Elapsed test time** (when measured) in two columns sized to their
  figures. At `1360 px` and up, they sit in the side rail beside the suite heading,
  filters, failures, and suites.
  - Empty runs omit the summary, comparison, suites, and rail.
  - The rail stays sticky only while showing a single summary (not when scripts are off
    and every group's summary displays). An inline script measures rail height so a rail
    taller than the viewport scrolls with the page.
  - Total and time units render at half the size of the Georgia hero figures, which scale
    down at `405 px` and below. Totals and baseline changes wrap when needed.
- **Scopes and baselines:** selecting a group tab replaces the headline summary with that
  group's summary; without scripts, every group's summary remains visible. Elapsed test
  time renders only when measured for that scope (individual case timings never supply
  aggregate runtime, because parallel execution overlaps and includes runner wait).
  Baselines show nonzero count deltas or `new`, and compare elapsed duration only when
  both scopes have measurements. Group measurements never imply a whole-run measurement.
  Failure, skip, and baseline deltas follow the passed figure; elapsed comparisons show
  faster or slower text below the duration.
- **Suites and failures:** failures render before grouped suites, open, with message and
  output. Suites nest by `::` or `.` segments, listing packages before suites and sorted
  alphabetically at every level; cases inside each suite sort alphabetically with outcome
  and time. Paths containing `/` or `\` and filenames with lowercase source extensions
  (such as `.spec.ts`) are not split on `.` so file-based classnames stay a single suite.
  When all cases pass, the first package/suite path in the first nonempty group starts
  open and others start collapsed. Any failed group fails the run.
- **Empty and status states:** empty runs, all-passing runs, and unmatched filters display
  distinct messages; an empty run without coverage displays that run's `unavailable`
  reason. The All groups summary and Markdown job summary show combined counts.
- **Slowest tests list:** inside the rail (`1360 px` and up), each summary lists up to
  five longest test times (time, name, suite) linking to `#test-<n>`. Ties sort by suite,
  name, and position. Skipped cases and cases without finite time are excluded; when none
  qualify, the list is omitted. A permanent note states that times are as reported and may
  include runner wait (parallel Swift Testing can report nearly identical inflated values
  across a suite).
- **Row IDs and deep linking:** every case row carries `id="test-<n>"` from its position
  in the run and highlights when targeted. A script opens ancestor folders, focuses the
  row, and clears search, **Failed only**, or group selection only when they hide the
  target. Without scripts, links remain valid.
- **Controls and responsive rows:** mutually exclusive group tabs (capitalizing the first
  character of the display label while preserving the original group identity), a labelled
  **Failed only** checkbox, and case/suite search progressively enhance the static page.
  Controls have `44 px` touch targets and wrap at `570 px` and below, where the underlined
  search takes a full row. Rows use `8 px` vertical padding, subtle package surfaces,
  reduced phone indentation, monospace names and times, fine separators, and hover
  highlighting. At `571 px` and up, rows display mark, time, name, then counts/skip
  reasons (reading order stays name, then time); at `570 px` and below, time and counts
  align right.

## History (`covane history`)

- Command signature:
  `covane history --runs <folder> --output <page.html> [--title <text>]`
- Reads one subfolder per commit (`tests/<commit>/totals.json`) inside `<folder>`; files
  and hidden folders are ignored. Writes the HTML page, `report.css`, and `latest.json`
  (newest published run folder, short commit, and optional `unavailable` reason) beside
  it.
- **Unreadable runs:** an unreadable runs folder, an empty runs folder, or any run folder
  with a missing, invalid, or wrong-`formatVersion` `totals.json` stops the command with
  status `1`, naming the offending file. Pruning old runs belongs to publishing, not
  `covane history`.
- **Inline SVG chart:** plots lines plus any recorded regions, branches, and conditions in
  reverse table order (including ties) using Fritsch–Carlson monotone cubic splines with
  zero overshoot, requiring no script for base rendering.
  - Vertical axis fits plotted values with a `5` percentage-point minimum span, grid lines,
    and percentages at top, middle, and bottom. Runs start `80 px` apart from the left until
    filling the chart width, then share the width evenly across up to `100` retained runs.
    Axis labels are HTML and markers stay circular when narrow viewports squeeze the chart.
  - Contiguous measured runs of two or more commits render as smooth paths without
    per-commit dots; only isolated single-commit islands and each series' rightmost measured
    anchor carry resting markers.
  - Runs without coverage or with `incompleteCoverage: true` break measured runs. Interior
    gaps between two measured commits are bridged by a single faint dashed line with no
    resting rings, while leading and trailing gaps omit bridges and do not force the axis to
    `0%`. Absent optional metrics break only their own series.
  - Multi-series crossings use SVG `<mask>` knockouts so higher-priority series (`lines`,
    then `regions`, `branches`, `conditions`) cross lower series cleanly, including over
    shaded highlight bands.
  - A subtle commit rail in a dedicated band underneath the bottom horizontal value line
    (between the plotted values and the date labels) marks every commit, using shorter
    dimmer ticks for coverage gaps so commit density and clickability remain clear.
- **Interactive chart and legend:**
  - A full-plot transparent hit overlay maps pointer coordinates into `viewBox` space on
    every event, snapping anywhere in a commit's vertical column to that commit.
  - Selected and hovered states render in separate SVG layers: the persistent selected
    layer shows a solid vertical guide, highlighted rail tick, and curve indicators (solid
    dots on measured values, page-filled hollow rings on dashed gap bridges, and rail plus
    guide only on leading/trailing gaps); moving the pointer displays an ephemeral dashed
    vertical guide, preview rail tick, preview markers, and readout without clearing the
    selected commit or turning the table page. Resting about `200 ms` within about `4 px`,
    clicking/tapping, or pressing arrow keys engages the chart so the table follows and
    reveals the selected row. Leaving an engaged chart keeps the selection; leaving before
    engagement clears the hover layer and restores the previous readout. Hovering or
    focusing a table row highlights the chart.
  - A neutral grey band behind chart lines highlights runs visible on the current table
    page (omitted when all runs fit on one page).
  - Dates beneath the chart mark the first run of each day in the viewer's locale and
    time zone, centered under the run (clamped to chart edges) and omitting labels that
    would collide on load or resize. No commit hashes render beneath the chart.
  - Flags above the chart mark runs whose line coverage moved by `1` percentage point or
    more from the previous run with coverage, showing a triangle and change matching the
    table's value and colour. Hovering shows the message; selecting scrolls to the row
    without letting rows passing beneath a still pointer steal selection. Colliding flags
    stack upward into as many rows as needed (including `44 px` touch targets on phones).
    Hiding Lines leaves flags visible.
  - A checkbox legend keys each recorded metric and the dashed no-data bridge. Series
    lines stay solid. Unchecking a metric hides its series, crossing mask cutouts, and
    markers via CSS even without scripts; with scripts, the vertical axis refits to visible
    series using precomputed transforms and labels.
- **Paginated runs table:** newest first with a descending sort indicator; ties sort by
  folder name. Columns appear in fixed order: commit, date, coverage metrics, tests, and
  message. Column widths stay fixed across pages, with message taking remaining space
  inside the shared `1600 px` container.
  - Each page holds as many rows as fit the viewport beside the header, Newer/Older
    controls, and footer, with a minimum of `10` rows. Pages fill by actual row height and
    refit on resize while keeping the selected run visible. Controls hide when all runs
    fit on one page.
  - Metrics show deltas against the previous run with complete coverage. Incomplete runs
    show percentages with red `partial` in each change slot, and "Tests failed: partial
    coverage" under the commit message on narrow viewports that hide change columns.
  - Unavailable runs show their escaped reason spanning coverage columns (and `Tests` when
    no test results exist).
  - Region, branch, condition, and `Tests` columns appear only when at least one run
    records them; runs lacking an optional metric show a dash and no chart point.
  - `Tests` cells show compact per-group counts (highlighting failed groups) or aggregate
    counts when ungrouped, linking to `<commit>/tests.html` when `hasTestsPage` is `true`.
    Lines break only between groups (long groups wrap internally), and separating dots
    stay at line end or start the next line without taking group width.
  - Narrow viewports hide date, tests, deltas, branches, and conditions in stages, keeping
    lines and regions on phones and displaying unavailable reasons in the message column.
  - Dates are emitted in UTC and formatted to the viewer's locale and time zone by script.
- **Header tabs:** link **Coverage** to the newest run with coverage (complete or
  partial, falling back to the newest run when none has coverage), **Tests** to the
  newest run with recorded test results (falling back to the default Coverage run's or
  newest run's `tests.html` when present; older totals omitting `hasTestsPage` omit the
  link), and mark **History** active.
- **Git HEAD metadata:** `covane history` never invokes `git` and reads commit metadata
  from each run's `totals.json`. Report generation reads HEAD's 7-character short commit
  and first subject line when `--commit` or `--subject` is omitted; passing both skips
  invoking `git`, and if `git` cannot read HEAD, omitted values are left out with a
  `covane: note:` on stderr while the command continues. `covane publish` also defaults
  to HEAD (failing if `--commit` cannot be read from HEAD, and falling back to an empty
  subject with a note). `covane unavailable` records only explicitly supplied values.
