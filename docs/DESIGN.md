# Covane design

The decisions behind Covane's input, output and look. Covane started as a CI tool in
Twin Panes (https://github.com/edudar/twin-panes), where it replaced
`llvm-cov show -format=html`: that report was one flat table of every file, a branch
column that is always empty for Swift, the runner's checkout path in every link, and a
dark mode that only swapped a few colours. A survey of other tools' reports
(coverage.py, Istanbul, JaCoCo, lcov, ReportGenerator, go tool cover, Codecov) set the
look below.

## D1: a Swift package, a library and a thin command

- `CovaneCore` holds the logic and works on values: it decodes the export, computes
  line states, and returns every page and the summary as strings. Reading sources is a
  closure the caller passes in, so tests need no files. Web assets
  (`Sources/CovaneCore/Web/`) are embedded at build time by `EmbedWebAssetsPlugin`
  (`EmbedWebAssets`), so `CovaneCore` does no runtime file I/O and releases stay a
  single binary.
- `CovaneCLI` (the `covane` command) parses arguments, reads and writes files and runs the
  programs it needs
  (`git`, `swift` and `llvm-cov` to make an export, D2, and any command wrapped by
  `covane record`, D10), nothing else.
- No dependencies beyond Foundation; argument parsing is hand-written, and HTML pages
  render through an in-repo Mustache-subset `TemplateRenderer`.
- The deployment target is macOS 12, the lowest Swift 6.4 builds for. CI tests and builds
  releases on `xcode-27` (macOS 27) with its default Swift, and on Linux (x64, arm64) and
  Windows (x64) with Swift 6.4, so on macOS 12 to 26 only the compiler's availability
  checks vouch for the binary. Releases before 0.4.0 need macOS 15.
- The release builds arm64 and x86_64 one at a time with SwiftPM's native build system and
  joins them with `lipo`: with Swift 6.3.3, one build of both architectures cannot resolve
  `EmbedWebAssetsPlugin`. The native build system is deprecated, so go back to one build
  once the default system is shown to work on the release runner.
- `--help` or `-h` where an option is expected prints that command's usage on stdout and
  exits 0; `covane`'s own help also lists the other commands. In a value's place they are
  the value. Bad arguments, including none, still print the usage on stderr and exit 64.

## D2: input is `llvm-cov export` JSON; line states come from segments

- Without `--export` the command makes the export for the SwiftPM package in the
  current folder, or in `--package-path <folder>` when given (passing `--package-path` to
  `swift package`, `swift build` and `swift test`; not together with `--export`):
  `xcrun llvm-cov export -skip-functions` on macOS (or `llvm-cov export -skip-functions`
  directly on Linux and Windows) with the `default.profdata` beside
  `swift test --show-codecov-path`. When `default.profdata` is absent after a failing test
  run but `*.profraw` files exist in that folder, Covane merges them with `llvm-profdata
  merge -sparse` (via `xcrun` on macOS) into a temporary folder without modifying `.build`,
  notes the recovery on stderr, and marks the run's `totals.json` with
  `incompleteCoverage: true` (D5); `--export` runs are never marked. The objects, in `swift build --show-bin-path`, are the
  bundles of the test targets `swift package describe` declares (`<target>.xctest`),
  the native build system's one `<package>PackageTests.xctest` (a flat executable on
  Linux and Windows), or Swift 6.4 Swift Build test targets (`lib<target>.so`,
  `<target>.so`, `<target>.dll`, `<target>-test-runner`, or
  `<target>-test-runner.exe`). Other `.xctest` bundles are ignored with a note, since
  removed and renamed targets leave theirs (on Linux and Windows, unmatched stale
  `.xctest` bundles do not block falling back to Swift Build libraries). A missing
  profile or declared bundle stops the command, as does a failing `swift` or `llvm-cov`,
  with its message. `--sources` defaults to `<package-path>/Sources` when `--package-path`
  is given, or `Sources` otherwise. Other projects, and builds with their own
  `--scratch-path` or configuration, pass `--export`. Rejected: every bundle in the
  folder, as left-over ones break the report or add old lines to it; SwiftPM's own export,
  which can miss test targets and outlive its run.
- `llvm-cov export -format=text` (format versions 2 and 3) gives, per file, `segments`:
  `[line, column, count, hasCount, isRegionEntry, isGapRegion]`.
- Per line, as llvm-cov's `LineCoverageStats` does: the segments starting on the line,
  plus the one still open from the line before, decide whether the line is **not
  code**, **covered** (count > 0), **missed** (count 0) or **partly covered** (covered,
  but a region starting on the line has count 0). The count is the highest region count
  on the line.
- Column ranges with count 0 are kept per line, so a page can mark the part of a line
  that never ran.
- **Checked against llvm-cov itself:** every line's count must equal the one
  `llvm-cov show -format=text` prints. A unit test runs this on five files from a real
  export (`Tests/CovaneCoreTests/Fixtures`).
- **Totals count distinct lines.** llvm-cov's own summaries add up lines per function,
  so a line holding a closure counts once per function on it. Covane's totals match
  what its pages mark, and differ slightly from `llvm-cov report`.
- **Region counts are llvm-cov's own**, from each file's `summary.regions`; the double
  counting above is only of lines. A file without a summary, or with no regions, has no
  region data. Rejected: counting region entries among the segments, since llvm-cov
  merges regions that start at one place and combines template instantiations first.
- **Overflowed counters:** a region whose counter wrapped around is clamped to
  `Int64.max` in the JSON. It counts as covered; the page doesn't print the number.
- **Only files under the sources folders are reported** (`--sources`, repeatable as
  `[label=]<folder>`). An export of a whole build also lists tests and generated code, so
  the others are left out rather than making every caller filter them; the command says
  how many on stderr. Overlapping sources folders, colliding relative paths across roots,
  or an export with none inside stops the command.
  Rejected: stopping at the first file outside, which needed an
  `-ignore-filename-regex` for each repository.
- **macOS system aliases:** on macOS `/private/tmp`, `/private/var` and `/private/etc`
  match their short spellings in either the export or `--sources`, because Foundation
  shortens the folder while the export keeps what the compiler recorded. Other symbolic
  links are not followed.
- **Sources must match the export.** A source file shorter than its segments reach
  changed after the tests ran, and the marks would land on the wrong lines, so the
  command fails, naming the file.

## D3: output is a static site with relative paths

- `index.html`, `report.css`, and `coverage/<path>.html` per source file, with paths
  relative to the matching sources folder, so no checkout path appears anywhere.
- A module is the first folder under an unlabelled sources folder (`Sources/<Module>/` in
  a SwiftPM package), or `<label>` when `--sources <label>=<folder>` is given.
- A little inline JavaScript (`Sources/CovaneCore/Web/Scripts/`) for sorting, filtering
  and jumping between misses; every page reads fine with scripts off.
- `report.css` is concatenated in filename order from `Sources/CovaneCore/Web/Styles/`.
  HTML pages and SVG charts render from `Sources/CovaneCore/Web/Templates/` via
  `TemplateRenderer` (D1), which HTML-escapes interpolated values by default (`{{...}}`)
  and keeps raw insertion explicit (`{{{...}}}`).
- Source text is escaped, not highlighted.
- With JUnit XML results, `tests.html` beside the index lists them: failures first,
  open, with message and output; then every suite folded (nested by `::` or `.` segments
  when present, packages before suites and sorted alphabetically at every level), its
  cases sorted alphabetically with outcome and time. Several files merge into one run, since
  `swift test` writes one for XCTest and one for Swift Testing. The headline links the
  page only when Covane wrote it; bare test counts show without a link, and the Tests tab
  (D4) appears only with the page.
- A Markdown summary with the same totals and a table of modules, for CI job pages.
  With region data (D2) it has a region total on its own line, and the table gives
  regions the same columns as lines, after them: `Region coverage`, `Missed` and the
  `Regions` count, with dashes for a module without region data. For an incomplete run
  recovered from raw profiles (D2), the summary states "Tests failed: coverage may be
  incomplete." and omits baseline deltas.

## D4: the look

- **Header:** a strong top rule, then the project's name (`--title`) in 36–51 px bold serif
  (down to 28 px on phones) beside the official covane logo and, where there is room, an
  italic "Test & coverage report" subtitle. The tabs sit at the right: plain **Coverage**
  (`index.html`), **Tests** (`tests.html`, omitted without a tests page) and **History**,
  shown only when a destination is available: reports built with `--pages-branch`,
  `--pages-ref`, or `--published` link to `../index.html`, the published history location
  (D9); standalone reports omit it. The current tab is underlined and has `aria-current`.
  The name and tabs share one line at every width. A small script measures the line, which
  depends on the project's name and the tabs there are: the subtitle goes first, then a long
  name wraps between its words, and only then do inline icons replace the tab words (which
  still name the links); a name still too long wraps anywhere beside them. The name,
  subtitle and words are centred on their lowercase letters. Without scripts the words stay,
  and at 710 px and below the subtitle hides and the tabs may wrap under the name. Source
  pages mark Coverage and show the file path below the byline; there is no Source tab. Links
  are relative to the page's folder (D3). The report writes a favicon only when a project
  icon is supplied. Below the masthead a narrow line gives the short commit in the link
  colour with a commit glyph, subject and build time, vertically centered. The time uses the
  viewer’s locale and time zone, with deterministic UTC text (`17 Dec 2026 · 04:26 UTC`)
  when JavaScript is disabled. The line wraps, omits what is missing, and ends in a double
  rule; at 710 px and below the subject follows the revision and time. The History page has
  no byline, since it covers many runs. Every page ends in a quiet "Generated by covane"
  footer, linking to the project website, with the tight transparent logo and lowercase
  serif wordmark, separated from the content by a double rule. The masthead is not sticky:
  it would take too much of a phone's height. The source page's gap bar is sticky instead
  (see Source page). The Tests and History headers carry no summary sentence: the test
  summaries and the commit list already show those numbers.
- **Coverage page:** line coverage as a large figure with covered of total (beside region
  coverage, see Regions), then a ruled strip of missed lines and files. Rules and
  whitespace set these apart; nothing is boxed. When loading a discovered baseline fails
  (D6), a subtle status banner (`<p class="baseline-notice" role="status">`) renders above
  them and the Markdown summary includes a `Note:` line so callers see why deltas are
  absent. For an incomplete run recovered from raw profiles (D2), a red-bordered banner
  (`<p class="incomplete-notice" role="status">`) renders above the metrics on the index
  page and above the file header on source pages, reading "Tests failed: coverage may be
  incomplete." with the failed count (on the index) and a link to `tests.html` when
  present; its pages omit all baseline deltas. On published Coverage and Tests pages, an
  amber-bordered banner (`<p class="not-latest-notice" role="status" hidden>`) is revealed
  by a small inline script whenever `../latest.json` names a different newest published run
  folder, stating that the viewer is not on the latest commit (and why, when the newest run
  has no coverage) with links to the latest commit and History; standalone reports omit it.
  With a baseline, show the line percentage-point change, missed-line count change
  and number of new file paths. The line metric puts its covered/total beneath the large
  value and a script-free SVG sparkline beside it, with baseline change beneath the chart.
  The 39–66 px figures and sparklines share a row down to 571 px, each sparkline beside its
  figure rather than at the far edge of its half; at 570 px and below the charts move below
  the metric text while line and region coverage remain side by side. The sparkline shades
  each measured segment and marks its latest measured point; one run alone is a single dot.
  It includes published runs and the current run (or the named baseline and current run).
  Points are oldest first, equally spaced, on an axis fitted to that metric's values;
  missing data only breaks the line (D7).
  Rebuilding a commit replaces its earlier point. No test counts on Coverage; the Tests tab
  opens results. The counts strip uses inline numeric values and labels, with baseline
  changes below and vertical dividers inset from the horizontal rules, each count starting
  at the left of its share of the strip. At 570 px and below
  the strip keeps the same columns, centred, with labels below the numeric values and long
  values wrapping within their own columns. Below, a **Files** heading shares its line with
  the tier legend, the filter and Compact (see Regions), and wraps them on narrow screens.
  Then a row per module with a thin bar, line percentage, missed lines and optional change,
  each folding out its files with the same columns under headings that stick to the top of
  the window while the table scrolls. Sortable name, percentage, missed and change columns
  and an underlined file filter with a search glyph; a nonempty filter with no matching
  file paths displays “No matching files” in a status region, cleared when a path matches
  or the query is cleared.
  Rows without a value (a dash or `new`) sort last either way. Sorting by **File** keeps
  folders before files among siblings at each level, sorting each group by name in the
  selected direction. The initial, script-free table also lists folders first and opens the
  first top-level folder. Manual folder disclosure is remembered by full relative path in
  browser storage scoped to the report directory. Search temporarily opens matching
  branches; clearing it restores the manual disclosure state while retaining the sort and
  Compact choice. With storage unavailable, disclosure still works for the current page.
  Other columns sort folders and files together by value. At phone width retain name and
  percentage of lines and, where there are any, of regions. The legend is visually hidden at
  710 px and below, but remains available to assistive technology. Only bars and percentages
  take the threshold colour, never rows. File links, open module names and disclosure
  chevrons use the link colour. Each row has a bottom rule, with tree guides and horizontal
  branches connecting file names. Rows have 8 px block padding, or 4 px in Compact. Hover
  highlights the file row and underlines its name.
- **Side rail:** at 1360 px and up the summary is a 280 px rail beside the files, which
  keep the rest of the width behind a fine rule; reading order is unchanged, and the
  baseline notice stays above both. The rail holds line and region coverage (figure,
  full-width sparkline, then covered of total and change on one row), the counts as a
  list, and any branch and condition figures. The bar takes as much spare width as the file
  name, or two thirds as much beside region Change, branch or condition columns, where an
  equal split breaks file names mid-word. The rail stays in view while the table scrolls only when all of it fits: the
  window is at least 720 px tall and there is no branch or condition figure. With branch
  or condition columns the bars are hidden from 1360 to 1599 px, where they would break
  file names mid-word. Rejected: the width limit alone, which leaves the summary pushing
  the table down between wide margins; content-sized columns at full width, which leave
  the right side empty.
- **Regions:** where the export has region counts (D2), which includes Swift, the page pairs
  the two metrics across a fine vertical rule: Line coverage beside **Region coverage** with
  its own sparkline of the same runs (none until a run recorded regions), then **Missed
  lines**, **Missed regions** (with its change since the baseline, `new` when that had no
  regions) and Files. After the line columns come the region share, Missed and, with a
  baseline, Change columns, all sortable and shown as lines' are; a file or module without
  region data shows a dash in each. One row of headings serves both: each metric's share
  column is headed **Lines** or **Regions**, stands out from the other headings and opens
  that metric's columns, with room before it. Rejected: a second row of group headings over
  share columns headed Cover, which crowded the header with rules and floating labels. A
  **Compact** checkbox beside the filter hides missed counts and reduces row padding,
  leaving the change beside the share when space permits. Compact is available with any
  combination of metrics. An active sort hidden by Compact or the viewport falls back to the
  related percentage (Lines for Overall). Normal is the default, the browser remembers the
  choice for later reports, and without scripts the table is normal. Where there are
  regions, branches or conditions, the row's bar shows the module's or file's overall state:
  the mean of the shares it has, so each metric counts equally, in that mean's tier colour;
  pointing at it names the mean and each share, and an Overall heading sorts by it.
  Rejected: pooling covered and total counts, which mixes units and lets the metric with the
  most items decide; the worst metric, which hides how the others stand. With lines alone
  the bar is their share, as before. On a phone the two metrics stay side by side and the
  counts keep one row. In tables with lines and regions the bars disappear at 810 px, missed
  counts at 710 px, and change values at 570 px. Tables with branches or conditions hide
  bars at 1040 px, missed counts at 900 px, and changes at 710 px to keep those extra
  metrics visible. From 1360 to 1599 px tables with branches or conditions also hide bars
  (see Side rail). At 710 px and below all tables omit missed counts. At 570 px and below
  all tables omit bars, changes, branches and conditions.
- **Branches and Conditions:** a further row of one or two figures, without sparklines, and
  two columns, last, only when some file in the export has `branches` or `mcdc_records`;
  otherwise the page has no trace of them. Each cell is the percentage in its tier colour
  and `covered/total`; a file or module without data while others have it shows a dash. A
  branch has two outcomes (true and false), each covered when its count is above 0, so a
  decision's total is 2 per branch. Conditions are MC/DC: one per flag in a record's
  condition array, covered when true. Sums are over files, as for lines. The figures show
  covered of total and the percentage-point change against the baseline (`new` when it had
  no matching metric). The columns aren't sortable and, like bars and missed lines, are
  dropped at phone width. Swift exports have none, so their reports omit both figures and
  columns; clang (`-fcoverage-mcdc` for conditions) and Rust export them.
- **Source page:** Coverage stays the active tab. Under the commit line come a return
  link (`← All files`, to the index), the file's path (folders muted, the file name bold)
  and compact inline file totals: lines, and regions where the export counts them, each
  with its share, covered of total and missed count (partly covered counts lines). The
  path and totals wrap on narrow screens. In the gutter, line numbers (anchor links) and
  hit counts stay visible during horizontal scrolling, on their own background apart from
  the code. A 3 px stripe on the hits' right edge gives each code line's state (green
  covered, amber partly covered, red missed), and a missed line's
  count is red. Missed lines have a pale red background and never-run regions inside a
  partly covered line a stronger one, so covered code stays plain to read. Both are
  translucent tints over the line's own colour: hovering a line, or selecting it (an
  anchor target, or selected text), changes that colour without hiding them. A minimap
  of gaps runs down the right edge. A **gap** is a run of consecutive missed or partly
  covered lines. A sticky bar holds the gap count and **Previous** / **Next** buttons
  with their `P` / `N` keys shown; the keys work without the buttons. The count reads
  `N gaps` until the reader passes the first one, then
  `Gap k of N` for the last gap whose first line is at or above where lines land (12 px
  below the bar, 56 px from the window's top or 68 px for coarse pointers, the same spot
  for anchors, minimap links and the keys). A button with nowhere to go is disabled. Pages
  with gaps leave room below the code so even the last gap can reach that spot. A file with no gaps says `No gaps`
  and has no buttons or minimap. Without scripts the buttons stay hidden and the count is
  static; the minimap and anchors still work. Long lines scroll inside the source area,
  and the code uses 12.5 px monospace at 1.75 line height. At 570 px and below, the code
  shrinks to 11 px and the path to 13 px.
- **No data:** a run without coverage (D8) keeps the masthead, commit line, footer and
  the report's rail layout. The rail holds the Line and Region coverage metric cards with
  a dash and "No data for this run". Beside them, the reason is the single heading (no
  second line restating it), followed by any test failures rendered with the Tests page's
  own `Failures` markup, and a row of links to all test results, the CI run and the last
  run with coverage (naming its commit) or "No earlier run has data". At narrow widths
  the body follows the cards. Rejected: a bordered card narrower than the page, and a
  sentence restating the heading.
- **Thresholds:** green at the high boundary and up, amber at the medium boundary and up, red
  below. The defaults are 90% and 75%; projects may configure whole percentage boundaries
  in the settings file (see the README). All coverage tiers use the same boundaries,
  stated in the index legend.
- **Theme:** light and dark from `prefers-color-scheme`. Every colour is a custom property
  in `00-tokens.css`, with project overrides appended to the site stylesheet. Five are
  brand colours in OKLCH at 245 degrees
  (slate blue): Page, Surface, Code, Text and Link, each with a light and a dark value.
  Muted text, rules, selection, gutter and highlight are mixed from them, so replacing
  the five re-colours the rest. Code text is paired with the Code background. Tier,
  change and chart colours are not mixed from the five (see Project colours and Tinted
  pages). Tier text colours are dark enough to read in the light theme; the graphical
  marks of coverage bars and source gutters use separate tier colours.
  The source editor uses light Code at 99.5% / 0.002 and dark Code at 12% / 0.012.
  Projects can override the hue and any brand token per theme, using the settings file
  and options described in the README. The CLI reads the settings and SVG bytes, and
  the core validates them. A custom icon is embedded as an SVG image data URL in the
  masthead and favicon, keeping the SVG out of the document's markup. Its footer
  retains the generator's logo.
  Every page uses fluid padding inside one centred 1600 px maximum width, so the masthead
  keeps its place between tabs, source pages and runs without data. Rejected:
  full-width pages, which left wide gaps between values and what they describe. Coverage and
  Tests section headings use regular 26–33 px serif type. Headings and prominent figures use
  Georgia, Times New Roman, then the system serif fallback. The former `ui-serif` resolved
  to New York in Safari and Georgia in Chrome on macOS, producing different numeral shapes
  and widths. Coverage and Tests hero figures request lining and tabular numerals where the
  face supports them, restoring the numeric setting that their font shorthands reset.
  Georgia on macOS retains its default old-style figures because it offers no lining or
  tabular alternatives. Controls use sans-serif, and code and numeric table cells use
  monospace. Thin rules and whitespace replace rounded cards. Coverage and Tests rows pad
  8 px vertically and History rows 6 px, and coarse pointers get 44 px targets. Usable at
  phone width.
- **Series colours:** each metric has one colour everywhere it is drawn (History chart,
  legend and Coverage sparklines), in tokens of its own (light / dark). By default Lines
  are violet (`#6a4fc0` / `#8f7ae6`), Regions pink (`#c84b9b` / `#e06aae`), Branches cyan
  (`#088298` / `#3dd2f1`) and Conditions the text colour. None is a tier colour or the
  link colour. Lines and Regions stay apart under simulated colour blindness; the four do
  not all do so in the light theme, where Regions and Branches come closest, and the
  interactive legend below the History chart lets each series be isolated (D7). Rejected:
  green lines and blue regions, which read as increases, coverage and links; amber
  branches, which read as partial coverage.
- **Chosen series colours:** the default series colours can collide with a project's own.
  So those of Lines, Regions and Branches that a project leaves unset are chosen for each
  theme when the report is built, from a hand-picked list: the three defaults, blue
  (`#1668dc` / `#4f9dff`), indigo (`#27408b` / `#a9c1ff`), plum (`#86207e` / `#e3a1ee`)
  and brown (`#7d5538` / `#c4a187`), each at 3:1 or more on any page a theme accepts. A
  colour is apart from another when their distance in OKLab is at least 0.07 in normal
  vision and 0.04 in simulated protanopia, deuteranopia and tritanopia (Machado et al.
  2009, full severity), just under the closest of the default series and link. The set
  taken is the first that keeps every chosen colour apart from the page, link, tiers,
  Conditions, the project's series colours and the other chosen ones, trying the defaults
  of the series left unset before the rest of the list, in list order. So the
  default report keeps its colours, a default gives way only to a colour that comes near
  it, and the same settings give the same colours. Where no set is apart, Lines and
  Regions are chosen without Branches, which not every run records, and Branches then
  takes the clash. A single series with no colour apart takes the one whose closest
  pair is farthest apart, then by the next closest pair. A series keeps
  its default where that is among those taken. Where a chosen colour is still not apart
  from the link, a tier or another series that the runs record, the command that
  builds the report or History writes a `covane: warning:` line naming the pair. Rejected:
  choosing from every hue, which gave unpleasant olives and two near-identical purples;
  greens or ambers in the list, which read as coverage; the farthest set even where the
  defaults are apart, which gave up violet for a second blue, or cyan for a lavender beside
  violet; and choosing only among the series the runs record, which would recolour a series
  when another first appeared.
- **Project colours:** beside the five brand colours, a project may set `high`, `partial`,
  `low`, `increase`, `decrease`, `lines`, `regions`, `branches` and `conditions` for each
  theme, in the settings file or by `--light-<role>` and `--dark-<role>`, with the same
  `#RRGGBB` form and the option winning. A tier colour replaces both its text and its
  graphical colour, so bars and numbers stay one colour, and with it what else takes the
  token: missed source tints and the Tests page's pass and fail marks. `increase` colours a
  change for the better (coverage up, fewer missed lines, a shorter run) and `decrease` one
  for the worse; they follow `high` and `low` unless set. The brand colours' contrast
  limits, which keep fixed colours readable, don't apply to these roles. Instead the command
  writes a `covane: warning:` line for each problem and still builds the report. Too faint
  is under 4.5:1 against the theme's page for `high`, `partial`, `low`, `increase` and
  `decrease`, which colour small text, and under 3:1 for the series. Too alike is closer
  than 0.07 in OKLab for two colours that mean different things: two tiers, increase and
  decrease, two series, a tier and a series, or any of these and the link colour. Only pairs
  with a role the project set are checked, so the defaults, and a custom link alone, warn
  of nothing. This check doesn't simulate colour blindness. Rejected: stopping the command, as
  the brand colours do, since a poor tier or series colour spoils some marks, not the page.
- **Tinted pages:** the fixed green, amber and red look muddy on a strongly tinted page,
  though they pass contrast. Where a theme's page has an OKLCH chroma above 0.02, which
  Slate Blue's own pages stay below, the tiers the project leaves unset are fitted to it,
  and the other theme and every untinted report keep the colours above. Each tier takes
  the end of its own hue family farther from the page's hue: green 145 or 180 degrees,
  amber 60 or 80, red 15 or 30. On a light page numbers and bars are fitted separately,
  each the lightest shade, at up to 0.17 chroma, that reaches its contrast with the page:
  6:1 for numbers, leaving room for the darker backgrounds they also sit on, and 3:1 for
  bars, so that amber bars stay orange. On a dark page only the hue turns, at about the
  default numbers' lightness and chroma (red a little darker, to stay apart from amber),
  and bars reuse the number colours. `increase`, `decrease` and the warnings follow the
  fitted colours. Rejected: dots, plain text or a panel behind the numbers in place of
  coloured numbers. Known limits: fitted amber text on a light page is rust, closer to red
  than the default amber, and light pages can be only so tinted within their contrast
  limit, so the threshold is mostly passed by yellow, green and cyan ones.
- **Printing the palette:** `covane colors` takes a report's settings file and branding
  options, no others, and prints on stdout a settings file of `hue` (when set), `light`
  and `dark`. Pasted unchanged it gives the same colours, so it holds only what a setting
  can pin without changing them: the project's colours as written, the series colours of
  Lines, Regions and Branches, and the fitted tiers of a tinted dark page. A tinted light
  page's fitted tiers differ between numbers and bars, so a `covane: note:` line names
  both colours instead. Also left out: brand colours the project didn't set, since setting
  one re-mixes the colours derived from it; the stylesheet's own tier colours, whose
  numbers and bars differ except for dark amber and red; and `increase`, `decrease` and
  `conditions`, which follow other colours unless set. The warnings are a build's, on
  stderr, with every series taken as recorded: the command reads no run, and only the
  series warnings depend on what runs record, not the colours. Rejected: separate number
  and bar settings, a new form for one case; printing only the series that published runs
  record. A colour pasted from the block counts as the project's: it is no longer chosen
  or fitted when the page changes, and it is checked as `Project colours` says, without
  the colour-blind simulation. So warnings can change although colours do not: a series
  warning may go away or become a `too alike` one, and a pasted fitted tier or series
  colour may be warned about for the first time. Rejected: leaving a warned-about series
  out of the block, which would hide the colour the warning is about.
- **Coverage badges** (`badge.svg`, `badge-lines.svg` and `badge-regions.svg`, D9): the
  report's masthead at 20 px, so a reader can tell where they come from. A navy plate with
  rounded corners carries Covane's logo tile (the report's own artwork), then for a metric
  its label in italic serif in the logo blue, a thin divider, and the run's percentage as
  the report writes it, in bold serif over a rule along the bottom. `badge-lines.svg` is
  labelled "line coverage", `badge-regions.svg` "region coverage", and `badge.svg` holds
  both on one plate as "lines" and "regions", since their tiers may differ. Each figure
  and rule takes the dark theme's tier colour (`--hit`, `--partial`, `--miss`, which a
  test holds equal to the stylesheet's) at the configured thresholds, or a neutral grey
  with "no data". They have this one look: no theme query, and custom palettes, hue and
  icons do not change it. A table of bold Georgia's advance widths sizes the value, and
  `textLength` scales another serif's glyphs into those widths. Rejected: a flat,
  shields-style badge, which said nothing about Covane.
- **Left out:** branch and condition counts in the Markdown summary, and per-line
  branch marks on source pages.

## D5: `totals.json` records each run's numbers

- Written beside `index.html` on every run, so later runs can compare with it (the plan
  in `docs/plans/report-history.md`). Not linked from any page.
- JSON, pretty-printed with sorted keys, so equal runs give equal bytes:
  `formatVersion` (an integer, now `1`), `commit` (as given by `--commit`, else HEAD's,
  D7), `date` (when the report was built, ISO 8601 in UTC to the second),
  `subject` (the commit's first message line, from `--subject`, else HEAD's, D7),
  `tests` (`total`, `failed`, `skipped`; left out without test counts), `lines`
  (`covered`, `total`), and `modules`: per module `name`, `lines` and `files`, per file
  `path` (below the sources folder, as in D3) and `lines`. The run, each module and each
  file also hold `regions`, `branches` and `conditions` (`covered`, `total`) where the
  export has that data, and lack the keys elsewhere; they came after version 1 shipped.
- Optional `testGroups` stores each group's label, counts and optional timings (D10).
  `hasTestsPage` records whether `tests.html` exists, so History can link it without
  guessing from test counts. Both fields were added without changing version 1; old
  files omit them and `seconds` when absent.
- A run without coverage (D8) also holds `unavailable`, the reason as text, with `lines`
  at 0 of 0 and no modules; every other run lacks the key. A run whose coverage was
  recovered from raw profiles after a test failure (D2) holds `incompleteCoverage: true`;
  complete runs omit it. Both came after version 1 shipped, and files without them still
  read.
- Line counts are the report's own (D2), not llvm-cov's summaries. Modules are ordered
  by name and files by path.
- `formatVersion` goes up only when a field changes meaning or goes away; readers
  accept their own version and refuse others. Adding a field keeps the version: `subject`
  came after version 1 shipped, and files without it still read.
- The date is the clock at build time, read by the command and passed in, since the
  library has no clock (D1) and no option supplies one.

## D6: `--baseline` compares with an earlier run

- `--baseline <totals.json>` names an earlier run's file (D5). The command reads it and
  passes it in (D1); the library does no I/O.
- With it, the index's table gets a **Change** column after missed lines, for
  modules and files: percentage points since the baseline to one decimal with a sign
  (`+0.4`, `-1.2`), `0.0` when the move rounds to nothing, and `new` for a module or file
  the baseline doesn't list. Files only in the baseline are not shown.
- The sign carries the meaning; colour echoes it with the tier tokens of D4 (green up,
  red down, muted for `0.0` and `new`). D4 describes when the column is visible and how
  sorting works.
- A baseline that can't be read, isn't a `totals.json` or has another `formatVersion`
  stops the command with a message and status 1; a report without the deltas the caller
  asked for would mislead. So does a baseline with `unavailable` (D8) or
  `incompleteCoverage` (D5): it has no complete numbers to compare with.
- `--pages-ref <name|ref>` (with alias `--pages-branch <name|ref>`) finds the baseline
  itself: the newest run by `date` whose `totals.json` has complete coverage (no
  `unavailable` and no `incompleteCoverage`), under
  `tests/<commit>/totals.json` on that Git ref of the repository the command runs in. Bare
  names resolve to `refs/heads/<name>` while `refs/...` values are used verbatim
  (`GitRef`). The command runs `git fetch --quiet <remote> <fullRef>` (where `--remote`
  defaults to `origin`) and reads the fetched tip (`git ls-tree --full-tree`, `git show`),
  so `tests/` is always read from the ref root regardless of the caller's working
  directory; `CovaneCore` only chooses among the decoded runs (`RunTotals.baseline(among:)`).
  No local branch is consulted.
- `--published <folder|url>` discovers the baseline from a local directory or a cloud
  object-storage prefix (using the same `PublishDestination` parsing and cloud CLI
  backends as `covane publish --output`, D9) instead of a Git ref. Passing more than one of
  `--baseline`, `--pages-branch`, `--pages-ref`, or `--published`, or passing `--remote`
  without `--pages-branch`/`--pages-ref`, is a usage error (status 64).
- Unlike a named file, a discovered baseline (`--pages-ref`, `--pages-branch`, or
  `--published`) is optional, and the exit status is unaffected. Any problem reading the
  source or a run prints a `covane: note:` line on stderr (scrubbed with
  `SecretRedactor.redact`). Partial skipped runs (unreadable `totals.json` or another
  `formatVersion`) are left out while remaining valid runs still provide deltas. An empty
  source, a source with no run that has coverage, or partial skips when other runs decode
  emit only the stderr note and pass `nil` for `baselineNotice`. Only when fetching or
  listing the source fails, or when discovered runs exist but none can be read, does
  `covane` pass a fixed, generic `baselineNotice` string to `CoverageSite` (rendered on
  `index.html` and as `Note:` in the Markdown summary, D4) and build without deltas.
- Region coverage shows its change the same way, `new` when the baseline recorded no
  regions. Table rows show changes for lines and regions, `new` for a row whose baseline
  recorded no regions.
- The line coverage figure shows the whole run's change beside the covered-line count, in
  the same style. The Markdown summary's line and region total lines end `, +0.4 since
  the baseline`, and its module table gets a Change column for lines, and one for
  regions where there are any, in the same text. The baseline's line total always
  exists, so that change is never `new`; the region total's is `new` when the baseline
  recorded no regions, as is a module's.

## D7: `covane history` lists the published runs

- `covane history --runs <folder> --output <page.html> [--title <text>]`. The runs folder
  holds one subfolder per commit (the 7-character short hash), each with that run's
  `totals.json` (D5); the page is written beside them, as `tests/index.html` in a site
  that keeps `tests/<commit>/`. Files in the runs folder and hidden folders are ignored.
- The page stays open and charts lines plus recorded regions, branches and conditions
  with inline SVG that needs no script. A run without data (or with incomplete coverage
  recovered after a test failure, D5) gets a muted grey dot on each
  series, at the value that series last had, and the dashed line across the gap passes
  through it; with nothing measured before, one dot sits at 0%, and the axis reaches down
  to it. The sparkline only breaks its line at a run without data, with no dot or dashed
  line, and leaves that run out of its axis: at 100 runs a dot is wider than the space
  between runs and looks larger than the latest point. Rejected: a strip under the chart's
  scale, which put the dots apart from the lines they interrupt. Absent metrics break
  their series. In
  the chart every recorded value has a dot, titled with its short commit (the month and
  day for a run without one), metric, percentage and counts, then the commit's message on
  a second line. A dot grows under the pointer, to show which one the title belongs to.
  With scripts, a crosshair and readout identify the selected commit and its metrics.
  The chart uses the reverse of the table’s order, including ties. Clicking or tapping the
  chart or using its arrow keys selects a run and reveals its row; hovering or focusing a
  row highlights the chart. A pointer moving across the chart moves only the crosshair and
  readout, so crossing it on the way to a commit link keeps the table's page. Once it rests
  about 200 ms (within about 4 px), or clicks, the chart is engaged and the table follows
  the pointer until it leaves. Leaving an engaged chart keeps the selection; leaving before
  that restores the previous one. Rejected: turning the page on every move, which lost the
  commit a reader was heading for. A table page holds as many runs as the window has room
  for beside everything else on the page, Newer, Older and the footer included, and never
  fewer than ten, so a short window scrolls. Each page is filled by its own rows' heights,
  so where rows wrap, pages differ in length. A change of window size refits the pages and
  keeps the selected run on the one shown; when every run fits there are no controls.
  Rejected: a fixed ten rows, which left a tall window mostly empty, and one size from the
  tallest row, which left room unused. Column widths stay fixed across pages, the subject
  column uses the remaining space, and History shares the other pages’ width limit (D4).
  Without scripts the browser’s titles and the full table remain. The vertical axis fits the plotted values
  (each sparkline's fits its own metric), with grid lines and percentages at its top,
  middle and bottom. The chart spans the table's width, as do its
  grid lines. Runs start at the left, 80 px apart, until they fill it; then they share
  the width, which has to hold the 100 runs publishing keeps (D9). With scripts, a neutral
  grey band behind the lines covers the runs on the table's page, reaching halfway to the
  runs on either side; when one page holds every run there is none. Grey keeps it apart
  from every series and from the link-tinted row highlight. Dates under the chart mark the
  first run of each day, in the viewer's locale and time zone, which is why a script
  writes them. Each is centred under its run, except where that would take it past the
  chart's edge, and one that would collide with the date shown before it is left out,
  also as the window resizes. No commits are written under the chart: there is no room
  for one per run, and the dots' titles and the list name them. Axis labels are HTML and
  dots don't stretch, so both keep their shape when a narrow page squeezes the chart.
  With scripts, flags above the chart mark each run whose line coverage moved by 1 point
  or more from the previous run with coverage: a triangle and the amount, read from the
  table's change and drawn in its colours, so a flag and its row agree. Pointing at a flag
  shows the commit's message; selecting one selects its run and scrolls to the row if
  needed, and rows that the scroll slides under a still mouse pointer don't take the
  selection. Each flag is centred over its run, kept inside the chart's column, and one
  that would collide with another goes in a row further up, with as many rows as it takes,
  so no move goes unmarked and none overlap. A few moves take a few rows, more on a phone,
  where touch targets are 44 px (D4); a history where most runs move stacks many. Rejected:
  leaving out what doesn't fit two rows, which hid moves. Hiding Lines with its legend key
  leaves the flags, which mark runs rather than belong to a series. A legend keys each
  recorded metric with a coloured checkbox and the no-data mark with a hollow grey ring. Series
  lines stay solid, since dashes already mean a gap. Clicking a metric's key hides or
  shows its series, no-data dots included; the key is a checkbox that the stylesheet
  reads, so it works without scripts. A small inline script then refits the axis to the
  metrics still shown, using the transforms and axis labels Covane computed for each
  choice of them; without scripts the axis stays fitted to all. The dot at 0% belongs to no series and
  stays, so while it shows
  every axis reaches 0%. The list shows commit, date, coverage, tests and subject
  (headed Message), in that order at every width: only the message has free length, so
  spare width falls at the page edge. It is newest first with a descending sort indicator;
  ties sort by folder. Each metric shows its change from the previous run with complete
  coverage. An incomplete run (D5) shows its percentages with red `partial` in each
  change slot, and "Tests failed: partial coverage" under the commit message on narrow
  pages that drop the change column. Unavailable runs show their escaped reason in one cell spanning the coverage columns, and
  the `Tests` column too when the run has no test results. Region, branch, condition and
  `Tests` columns appear only when any run recorded them; runs with coverage but without one
  show a dash and no point. Each `Tests` cell shows compact per-group counts (highlighting
  failed groups) or aggregate test counts without groups, and links to `<commit>/tests.html`
  when `hasTestsPage` is true. A line breaks only between groups, and a group too long for
  the column wraps within itself. The separating dot ends a line where it fits and otherwise
  starts the next, so it never takes width from a group. At narrower
  widths the table hides the date, tests, deltas, and optional branch and condition columns
  in stages, keeping both
  lines and regions at phone widths and showing unavailable reasons in the message column.
  Dates are written in UTC, and a small inline script formats them according to the viewer’s
  locale and time zone.
- Header tabs link Coverage to the newest run with coverage (complete or partial, falling
  back to the newest run when none has coverage) and Tests to the newest run with recorded
  test results (falling back to the default Coverage run's or newest run's `tests.html` when
  present), and mark History current. Older totals omit `hasTestsPage`, so their Tests link
  is conservatively omitted. The optional field keeps format version 1 (D5).
  The command writes `report.css` and `latest.json` (newest published run folder, short
  commit and optional `unavailable` reason) beside the page.
- The subject is the commit's first message line, kept in `totals.json` (D5); without
  it the cell stays empty. A report takes it, and the commit, from HEAD of the repository
  it runs in, as `publish` does (D9), so a workflow needs no git calls of its own.
  `--commit` and `--subject` each override their own value; with both, git isn't run.
  HEAD's commit is recorded as its first seven characters, the form published runs hold,
  so rebuilding it replaces its trend point (D4). Where git can't read HEAD (no checkout,
  no commit yet, no `git`, or git refusing the folder), the values not given are left out
  (D5) and a `covane: note:` line gives git's reason; the report is still built.
  `unavailable` records only what it is given. This reverses the earlier rejection of
  reading git from Covane: the dependency on a checkout is optional, and every caller
  was repeating the same commands.
- A runs folder that can't be read or holds no run, a run folder whose `totals.json` is
  missing or isn't one, or has another `formatVersion`, stops the command with a message
  naming the file and status 1: a list silently missing a commit would mislead.
- Pruning old runs is the publishing script's job, not Covane's.

## D8: `covane unavailable` publishes a run without coverage

- `covane unavailable --output <folder> --reason <text> [--title <text>] [--commit <sha>]
  [--subject <text>] [--run-url <https-url>] [--junit <[label=]file|folder>]...` lets CI
  publish a commit whose tests failed or left no profile data. Earlier runs stay.
- It writes `index.html` (the project's name, the report's metric cards showing no data,
  the reason as the single heading, any failed test blocks in the Tests page's markup,
  links, commit details and shared tabs), `tests.html` (grouped results
  or an empty state), `report.css` and `totals.json` (D5) with `unavailable` set.
  The reason is CI's text and is HTML-escaped wherever it appears.
- Both `unavailable` and `publish` accept `--run-url` (HTTP or HTTPS only) and labelled
  JUnit inputs. The no-data page links directly to available test results. Published
  no-data pages link to the latest retained available report;
  without one they say "No earlier run has data". Standalone pages omit History (D4).
  Saved totals include test counts, groups and `hasTestsPage` (D5).
- `totals.json` keeps `formatVersion` 1: `unavailable` is an added field, and the zero
  `lines` and empty `modules` mean readers that ignore it still read the file (as 0 of 0).
  Rejected: making `lines` optional, which would change what version 1 files promise.
- A report that can't be built still writes `--summary`, so the CI job page isn't empty:
  the commit, "Coverage unavailable" with the command's error, and the counts of the JUnit
  results (or `--tests` counts) that can be read. A missing or unreadable JUnit file is
  noted on stderr and left out, never replacing that error. Paths in the reason are given
  relative to the folder the command ran in. The exit status stays 1, so a CI check fails
  as before; argument errors (64) write nothing. Rejected: `--summary` on `unavailable`,
  run by the report script after a failure, which every caller would have to repeat and
  which doesn't know the error.
- Such a run is never a baseline: `--baseline` naming one stops the command with status 1
  (D6). The history (D7) lists it with the reason in place of coverage and links its
  folder; direct visits still open its no-data page, while the site root redirects to the
  newest run with coverage (complete or partial), falling back to the newest run only when
  no retained run has coverage.
- Exit status as the other commands: 64 for bad arguments, 1 for anything else.

## D9: CI publishes every commit's report to `covane-data` and GitHub Pages

- Covane's own CI builds `covane` from the commit under test (`swift build -c release
  --product covane`) and makes the report with it, instead of a pinned release. The
  report covers Covane's own sources and so should show what the code under test does;
  a new option needs no release before CI can use it. Rejected: the pinned release
  (`scripts/covane.lock`), which delayed every report feature by a release. Twin Panes
  still pins a release. If the build fails, the run stays red and publishes nothing.
- Two commands do the work (plan `docs/plans/publish-action.md`). The `macOS` job calls
  the `covane` it built, which makes the export itself (D2), with `--pages-branch
  covane-data` (D6) and the job summary's file as `--summary`. The `publish` job runs on
  `ubuntu-latest` (native Linux GNU `tar` for `actions/upload-pages-artifact`, lower runner
  cost, and dogfooding the Linux build and `--output`), installs Swift 6.4, builds
  `covane`, downloads the `macOS` artifacts, and calls `covane publish --site ...
  --pages-branch covane-data --output build/pages --tests-outcome ... --report-outcome
  ...`, then uploads `build/pages` with `actions/upload-pages-artifact@v3`. A separate
  `deploy` job on `ubuntu-latest` (`needs: publish`, `permissions: pages: write, id-token:
  write`, `environment: github-pages`, `concurrency: group: pages`) deploys via
  `actions/deploy-pages@v4`. This workflow, `publish.yml` and `swift.yml` name the Pages
  artifact after the run attempt and pass that name to `deploy` as a `publish` output:
  a re-run adds artifacts to the same run, and `deploy-pages` rejects two with one name.
  No shell decides anything about runs. CI calls `covane` as an
  adopter would, so it exercises the same path. Rejected: a script wrapping the calls
  (`scripts/test-report.sh`), whose export, results and subject handling every adopter
  would have had to copy (plan `docs/plans/setup-simplification.md`).
- Pushes to `main` publish; pull requests never do, so forks need no write access. The
  `publish` job alone has `contents: write` (to push `covane-data`), and its runs are
  serialized (concurrency group `covane-data`, never cancelled). It runs even when the
  tests failed, since then the built report (or the unavailable page if no report was
  built) is what the commit gets. Classic branch deployment (publishing directly to
  `gh-pages` without `--output` or `deploy-pages`) remains supported when Pages source is
  set to a branch.
- `test-cross-platform` runs one matrix across `macOS` (`xcode-27`), `Linux x64`
  (`ubuntu-latest`), `Linux arm64` (`ubuntu-24.04-arm`), and `Windows x64`
  (`windows-latest`). Linux and Windows use Swift 6.4 and macOS the image's default. CI
  uses `-latest` labels where GitHub offers them, except on macOS: macOS 27 is served as
  `xcode-27`, and `macos-latest` queued as badly with an older Swift. The Linux release
  builds stay on 24.04: the binaries link the builder's `glibc`, so a newer image would
  raise the oldest distribution they run on. The `macOS` leg runs
  `swift-format` lint, checks the `x86_64` macOS 12 build, writes the `test-report` and
  `report-outcomes` artifacts (so `publish` does not depend on matrix job outputs), and
  uploads `test-results`; an absent artifact is tolerated, because `covane publish`
  doesn't read the site when an outcome says it failed. A separate `test-results` artifact
  carries JUnit XML and measured elapsed timing even when tests or reporting fail. The
  publish job passes its folder as `--junit unit=<folder>` (D10) and the Actions run URL
  as `--run-url`, so no-data runs retain available results and link back to CI. The folder
  holds only test XML, from XCTest and Swift Testing alike under the `unit` label; labels
  describe test sets, not frameworks.
- The reporting job builds test binaries with coverage before timing
  `swift test --skip-build --enable-code-coverage` with `covane time`. The built-in
  command records the interval for both the `unit` group and the whole test run in
  `build/results/timing.json` (D10), preserving the test command's exit status.
  If tests never start, missing timing leaves the duration absent.
- The `publish` job builds `covane` from its own checkout rather than passing the test
  job's binary on, which would lose the executable bit and tie the jobs together. Its
  checkout keeps the token, which `covane publish` pushes with.
- Layout of the published site (and `covane-data` / `--output`): `tests/<run>/` per run
  (40- or 64-character hex SHAs shortened to 7 characters; other valid IDs kept as-is),
  `tests/index.html`, `tests/report.css` and `tests/latest.json` from `covane history`
  (D7, titled covane), a root `index.html` that redirects to the newest run with coverage
  (complete or partial, falling back to the newest run when none has coverage) with a
  `<meta http-equiv="refresh">` and no script, and the root badges (D4). `.nojekyll` is
  written for Git refs and local `--output` directories and omitted on cloud object-storage
  uploads.
- **Badges:** every publish rewrites the badges (D4) from the kept runs, so a repository
  can show its coverage in its README from a stable URL, with no third-party service,
  secret or commit to `main`. All show the run the baseline rule picks (D6): the newest
  with coverage, so they keep their values while the newest run has none. A badge says "no
  data" when that run lacks its metric, or when no kept run has coverage. A cloud
  `--output` gets them as `image/svg+xml`, named rather than left to each CLI's guess from
  the extension, with `Cache-Control: max-age=300`, raw.githubusercontent.com's lifetime,
  since GitHub's image proxy follows the origin's. On its own it uploads them after the
  root `index.html`; with a Git ref too, the mirrored site includes them but sets no cache
  lifetime, so they are uploaded again after the mirror. Making them publicly readable is
  left to the bucket's owner. Rejected: always showing the newest run, as the redirect
  does, which a failed run would blank; a shields.io endpoint JSON, which makes every view
  depend on a third party and needs a public HTTPS site; a badge route on the website
  Worker (D12), a public service to run that could cover only public GitHub repositories;
  and committing badges to `main` or a gist, which needs another token and adds commits.
- `covane publish` targets `--pages-ref`/`--pages-branch` (with `--remote`, default
  `origin`), `--output <folder|url>`, or both (at least one is required). When `--output`
  is a local directory, it writes the assembled site there for `upload-pages-artifact` or
  custom hosting. When `--output` is a cloud object-storage URL (`PublishDestination`: AWS
  S3 `s3://` or HTTPS, Cloudflare R2 HTTPS, GCP Cloud Storage `gs://` or HTTPS, Azure Blob
  Storage `wasbs://` or HTTPS), it shells out to `aws`, `gcloud`, or `az` on `PATH`
  (`CloudStorageCommand`), keeping Foundation as the only library dependency (D1).
- Cloud storage operations check bucket/container reachability before treating an empty
  prefix as empty, scope per-run syncs and pruning to `tests/<commit>/`, retry transient
  network, timeout, throttling, and 5xx failures (`CloudErrorClassifier`) with bounded
  backoff, and scrub credentials, SAS tokens, and keys from diagnostics (`SecretRedactor`).
- The newest 100 runs by `totals.json` date are kept; older folders are removed in the
  same commit (and deleted from cloud/directory targets). The run just published is never
  pruned, whatever its date, and counts toward `--runs-to-keep`. Runs without coverage
  count like any other.
- Baseline: `--pages-branch` / `--pages-ref` (D6) takes the newest published run whose
  `totals.json` has complete coverage (no `unavailable` and no `incompleteCoverage`, D5,
  D8). Pull requests read the ref too (the
  checkout's token can read it), so they get deltas against `main`. With no ref or no such
  run, the report has no deltas; a published file `covane` refuses (another
  `formatVersion`) is skipped with a note.
- A run whose tests failed still publishes its built report when the report step
  succeeded, so test failure details and available coverage remain visible. When tests
  failed without a built report, were skipped, or the report couldn't be built, it
  publishes the unavailable page (D8) with the reason "The package tests failed", "The
  package tests did not run" or "The coverage report could not be built"; the job stays
  red. The reason names what failed and nothing about the runner. `covane publish` chooses
  the page from the step outcomes, so a lint failure that skips the tests also publishes
  "did not run". A job that produced no outputs counts as skipped.
- `covane publish` decides in `CovaneCore` (the run folder from the commit, which runs to
  prune, the unavailable reason from the step outcomes, the root redirect, the badges); the
  command does the git and file work in a temporary worktree of the repository it runs in,
  so credentials already configured for `--remote` are used and the user's working tree and
  branch are untouched. A missing ref starts as an orphan. The commit is `Publish
  <sha>: <subject>`, made with `GIT_AUTHOR_NAME`/`GIT_AUTHOR_EMAIL` and without hooks or
  signing. `--commit` must be a non-empty ASCII `[A-Za-z0-9._-]` identifier not starting
  with `.` (`PublishedLayout.runFolder(forCommit:)`: 40- or 64-character hex SHAs are
  shortened to 7 characters; other valid IDs are kept as-is), so a folder name can't
  leave `tests/`.
- `CommitAuthor` resolves the Git commit author from `GIT_AUTHOR_NAME` and
  `GIT_AUTHOR_EMAIL` (when both are non-empty), then CI provider defaults (`GITHUB_ACTIONS`
  uses `github-actions[bot]`; `GITLAB_CI` uses `GITLAB_USER_NAME`/`GITLAB_USER_EMAIL` or
  `GitLab CI`), local `git config`, and finally `Covane <covane@covane.edudar.dev>`. A
  rejected push starts again from the remote ref and rebuilds the list, since replaying
  onto it would conflict in `tests/index.html`; it is tried once more.
- The report and `covane publish` both take the commit and subject from the checkout
  (D7). On a pull request they are the merge commit's.

- Repositories install Covane with `uses: edudar-dev/covane/scripts/setup@vX.Y.Z`, a
  composite Action (`scripts/setup/action.yml`, logic in `scripts/setup/install.sh`) that
  installs the release whose
  version is the Action's own tag (`github.action_ref`), so pinning the Action pins the
  binary and a release's report options always match its Action. It downloads the
  runner's per-target archive (`.tar.gz` on macOS/Linux, `.zip` on Windows) and
  `SHA256SUMS.txt` (`gh release download` when `gh` and a token are there, else `curl`),
  fails on a checksum mismatch, unpacks into `$RUNNER_TEMP` and appends the bin folder to
  `$GITHUB_PATH`. A `version` input overrides the tag; a branch ref without it is an
  error. Supported on macOS, Linux (x64, arm64), and Windows (x64); nothing is cached.
  The shell has no Swift tests; it was
  rehearsed against a published release (plan `docs/plans/publish-action.md`). Rejected:
  a pin script each repository vendors (`covane.sh` and a lock file), which every
  adopter would copy and keep current.
- **Root report Action (`action.yml` + `scripts/setup/report.sh`):** `uses: edudar-dev/covane@vX.Y.Z`
  installs `covane` via `scripts/setup/install.sh` unless already on `PATH` (keeping `setup` for
  callers that run `covane time` or `covane record` beforehand), defaults `--output` to
  `$RUNNER_TEMP/covane/site`, `--title` to `github.event.repository.name`, `--pages-ref`
  to `covane-data`, and `--summary` to `$GITHUB_STEP_SUMMARY`, and uploads one
  `covane-report` artifact holding `site/`, `meta.json` (`title`, `pagesRef`, `published`,
  `remote`, `testsOutcome`, `reportOutcome`, `junit` labels/paths, `timing`), and any
  JUnit/timing files needed on failure.
- **Reusable publish + deploy workflow (`.github/workflows/publish.yml`) and `publish`
  Action (`scripts/publish/action.yml`):** GitHub Actions allows `environment: github-pages` and
  `permissions:` only on jobs, never inside a composite Action. Putting `environment:
  github-pages` on `test` would break pull requests (default protection restricts
  deployments to `main`) and expose write permissions to code under test on same-repo PRs.
  Calling `publish.yml` only on `push` to `main` keeps the caller's `test` job strictly
  `contents: read`. Internally `publish.yml` splits `publish` (`contents: write`,
  `concurrency: covane-data`) and `deploy` (`pages: write`, `id-token: write`,
  `environment: github-pages`, `concurrency: pages`), resolves the release tag from
  `job.workflow_ref` (with `version:` override and `SHA256SUMS.txt` verification), and
  calls `covane publish --bundle` so `meta.json` parsing (`title`, `pagesRef`,
  `published`, `remote`, `testsOutcome`, `reportOutcome`, `junit`, `timing`, with CLI
  flag overrides) lives in `CovaneCore`/`CovaneCLI` rather than shell scripts. Because
  GitHub validates caller permissions against every job in a reusable workflow even when
  `deploy: false` skips `deploy`, Classic `gh-pages` and cloud storage (`s3://`, `gs://`,
  `wasbs://`, R2) callers use `uses: edudar-dev/covane/scripts/publish@vX.Y.Z`
  (`scripts/publish/publish.sh` -> `covane publish --bundle`) to avoid granting
  `pages: write` and `id-token: write` (and `publish.yml` does not expose `output`, since
  `output` conflicts with `deploy: true` and belongs on `scripts/publish/action.yml`).
- **Turnkey SwiftPM workflow (`.github/workflows/swift.yml`):** layers `test`
  (`contents: read`, optional `SwiftyLab/setup-swift`, `swift build --build-tests
  --enable-code-coverage`, `covane time` around `swift test --skip-build
  --enable-code-coverage`, report + `meta.json` + `covane-report` upload) with `publish`
  (`contents: write`) and `deploy` (`pages: write`, `id-token: write`) on pushes to the
  repository's default branch.
- **`--run-url` auto-inference (`CIRunURL`):** when `--run-url` is omitted in `covane
  publish` or `covane unavailable`, `CovaneCore` infers it from GitHub Actions
  (`$GITHUB_SERVER_URL/$GITHUB_REPOSITORY/actions/runs/$GITHUB_RUN_ID`) or GitLab CI
  (`$CI_JOB_URL`), validating `http`/`https` and letting an explicit `--run-url` win.
  `--summary` and `--pages-ref` stay explicit in the CLI so local runs have no hidden
  side effects.

## D10: named test groups

- `--junit` takes an optional label (`--junit smoke=smoke.xml`). The first `=` separates
  label and path; either part must be nonempty. Files with the same label merge, in
  first-seen group order; unlabelled files share one group. Flattened cases retain input
  order, and the aggregate counts include every group.
- A folder in place of a file stands for the `.xml` files directly in it (not those in
  its subfolders), in name order, each under the input's label. Which files SwiftPM writes
  depends on the test frameworks and flags (XCTest's only seen with `--parallel`), so
  naming them one by one can fail. A report refuses a missing folder or one without
  `.xml` files; `unavailable` and `publish` note it on stderr and go on, since the tests
  may have stopped before writing anything. For them, nothing at a path that doesn't end
  in `.xml` counts as a missing folder; a missing `.xml` file and malformed XML are
  errors everywhere.
- `totals.json` stores optional `testGroups` (label, counts, optional `elapsedSeconds`)
  and optional run-level `elapsedTestSeconds`. These are runner-measured intervals.
  The legacy group `seconds` sum remains readable, is omitted in new reports and is
  never compared with an elapsed measurement. Optional fields preserve D5's version 1.
- Tests leads with the combined summary, pairing **Tests passed** (passed/total) and
  **Elapsed test time** whenever both exist, in two columns sized to their figures.
  From 1360 px they are stacked in the rail (D4) beside the suite heading, filters,
  failures and suites; an empty run has no summary, comparison, suites or rail: "0 of 0" and a fall from the baseline would read as results. The rail stays in view only
  while it shows one summary, so not when scripts are off and every group's summary shows.
  The list of slowest tests below makes its height depend on name lengths, so a script
  measures it and lets a rail taller than the window scroll with the page.
  Rejected: figures and rows stretched across the page. The smaller total and time
  units follow the main Georgia figures at half size, with the main figures reduced at
  405 px and below. Totals and baseline changes can wrap. Selecting a group replaces
  the headline metrics with that group's summary. Without scripts all summaries remain
  visible. Each shows elapsed test time
  only when a measurement exists for their scope. Individual case timings can overlap
  and include runner wait, so they never supply aggregate runtime. Baselines add nonzero count
  deltas or `new` and compare elapsed time only when both scopes have measurements.
  Group measurements never imply a whole-run measurement. Failures appear before grouped
  suites, with failed paths open. When every case passed, the first package/suite path
  in the first nonempty group starts open, following the package-first alphabetical
  tree order. Other paths remain collapsed. Failure, skip and baseline count changes
  follow the passed figure; the elapsed
  comparison identifies faster or slower times below the duration.
  Empty runs, all passing and unmatched filters have distinct messages; an empty run without
  coverage (D8) gives that run's reason. The All groups
  summary and job summary show combined counts. Any failed group
  fails the run.
- `--test-timing <file>` accepts optional run `elapsedSeconds` and optional `groups`
  entries (`label`, `elapsedSeconds`) as JSON on report, unavailable and publish.
  Missing or null labels match unlabelled inputs. Durations must be finite and
  nonnegative, with unique group labels. Complete reports reject unknown groups.
  Unavailable reports retain measurements only for groups with available JUnit files.
  A missing timing file is noted on stderr and leaves duration absent. Other read
  failures and malformed timing stop report generation.
- Below its figures, each summary lists its scope's five longest test times as time, name
  and suite, each leading to its row: a reader sees where test time goes without opening
  every suite. Equal times order by suite, name and position. Skipped cases, which did not
  run, and cases without a finite time are left out; without any, the list is too. A note
  under the heading says the times are as reported and may include waiting for the runner:
  parallel Swift Testing reports many tests of a suite at nearly the same large value, and
  the XML does not say so (#15), so the note always shows. The list appears only with the
  rail, from 1360 px; above the suites it would push them down. Rejected: choosing the
  entries in the browser.
- Every case row has an `id` from its position in the run, `test-<n>`, so a link can lead
  to it; the linked row is highlighted. A small script opens the folders above it and
  focuses it, as not every browser opens them itself, and clears the search, **Failed
  only** and the group selection only when they hide it. Without scripts the list and its
  links stay, and the folders open where the browser does that.
- Mutually exclusive group tabs, a separate labelled failed-only checkbox and case/suite
  search progressively enhance the static results with a small inline script; without
  scripts every group remains readable. Tab labels capitalize the initial character of
  the group name; the original group identity is preserved.
  The controls have 44 px touch targets and wrap at 570 px and below, where the
  underlined search occupies a full-width row. Suite and case rows use the Coverage
  page’s 8 px normal padding, subtle package surfaces, reduced phone indentation,
  monospace names and times, fine separators and case hover highlighting. At 571 px and up
  a case row reads mark, time, name, and suite and package counts and skip reasons follow
  the name, so no value sits across the page from what it describes; the reading order
  stays name, then time. At 570 px and below time and counts sit at the right.
- `covane time --output <file.json> [--group <label>] -- <command> [args...]`
  measures a command start to finish with a monotonic clock and inherited I/O. It writes
  D10's timing JSON on normal or failing exits, mapping signals to 128 plus the signal.
  A group label adds the same interval for that group; otherwise only the run is timed.
  Before launching, it writes an empty timing object to clear stale measurements and
  validate the output path. A launch or write error exits with status 1. Build test
  binaries before timing the runner so compilation stays outside the measured interval.
- `covane record --output <file.xml> --suite <name> --name <case> [--classname <name>]
  -- <command> [args...]` wraps any non-JUnit command into a standard single-case JUnit
  XML file, streaming stdout and stderr live while buffering them, measuring elapsed time,
  recording failure details and captured output on non-zero exit, and exiting with the
  command's own exit code. Multiple files in one folder merge automatically under
  `--junit <label>=<folder>`.

## D11: other channels repackage the GitHub release through cli-pack

- A tag's release carries the SwiftPM artifact bundle (macOS universal + Linux x64 and
  arm64) with its `.sha256`, per-target archives (`covane-X.Y.Z-macos-arm64.tar.gz`,
  `-macos-x64.tar.gz`, `-linux-x64.tar.gz`, `-linux-arm64.tar.gz`, and
  `-windows-x64.zip`, each with LICENSE and README), `SHA256SUMS.txt` for those archives,
  `release-meta.json` (each target's minimum macOS), `install.sh`, and `install.ps1`.
- The installers and publishers come from `edudar-dev/cli-pack`, which the workflows pin at
  `v1.1.2`, configured by `packaging.toml`; this repository holds no packaging code.
  Rejected: our own publishers under `packaging/`, which duplicated what the shared tool
  does ([plan](plans/packaging.md), superseded).
- Every channel enforces D1's macOS floor. cli-pack reads it from the binary's headers,
  and `[platform.macos] min_version = "12"` in `packaging.toml` guards it: a binary that
  needs a newer macOS fails the smoke test or the release's asset preparation. The wheels
  are tagged for it, the formula and the npm launcher check it, and `install.sh` refuses
  an older system. Changing the deployment target means changing this setting too.
- Channels: npm `@edudar.dev/covane`, a wrapper over one package per target
  (`macos-arm64`, `macos-x64`, `linux-x64`, `linux-arm64`, `windows-x64`); PyPI `covane`,
  one wheel per target; the formula in the tap `edudar-dev/homebrew-covane`; and `install.sh` /
  `install.ps1`, which default to the version of the release they are attached to.
  Publishers and installers check `SHA256SUMS.txt`. Channels start at 0.4.0: earlier
  releases lack the archives, and the formula's test needs `covane --help` (D1).
- CI and the release workflow run cli-pack's smoke test on a stand-in script, not on
  the built binary, so it checks no macOS floor. The release workflow checks the real
  binary's architectures and usage itself, and asset preparation reads its floor.
- After a release each channel is its own job, only when the repository variable
  `PUBLISH_NPM`, `PUBLISH_PYPI` or `PUBLISH_HOMEBREW` is `true`. npm and PyPI use
  trusted publishing, which needs npm 11.5.1 or newer (Node 24). The PyPI job builds the
  wheels with cli-pack and uploads them in its own step, because PyPI's upload action fails
  inside another composite action. The tap push needs the `HOMEBREW_TAP_TOKEN` secret.
- Each of the six npm packages has its own trusted publisher, for `release.yml`, with
  `npm publish` allowed. npm expires one that does not publish within two days of being
  created, while `npm trust list` still shows it, and the publish then fails with E404.
  Create publishers just before a release.
- A manual run with no `release_tag` builds the assets as 0.0.0 and publishes nothing.
  With one, it publishes that existing release to the one channel it names, and only
  rehearses unless `dry_run` is off. That retries a failed channel and fills a channel
  added after the release. `.github/scripts/validate_release.py` first refuses a tag that
  is not a stable release, a real publish whose `PUBLISH_*` variable is not `true`, and a
  Homebrew publish of any release but the latest, which would downgrade the tap.

## D12: the website is one Cloudflare Worker

- `site/worker.js` serves the page at `/` and `/index.html`, the latest release's
  `install.sh` and `install.ps1`, 404 for other paths and 405 for methods other than GET
  and HEAD. `site/page.js` holds covane's copy and pickers, `site/how.js` the flow art and the report
  history picker and `site/preview.js` the report preview. `site/edition.js` provides the
  shared layout. `site/banner.js` and `site/circuits.js` supply covane’s pixel landscape, owl
  and paired banner coverage traces, and `site/gutters.js` renders the desktop side gutters.
- The report preview is the published report itself, an iframe of
  `https://edudar-dev.github.io/covane/`, whose redirect leads to the newest run, so new
  runs show without a website change. It is the one request the page makes to another
  host; the rest of the page does not depend on it, and "Open latest" links the same URL
  in case the frame fails. The frame is sandboxed: scripts and popups, no navigation of
  the page. Expand is a checkbox that gives the preview the full row, on wide screens
  only. Rejected: screenshots or a bundled snapshot, which go stale.
- `/images/` still passes the README's screenshots through from `docs/images` on `main`,
  though the page no longer shows them. A failed fetch answers 502.
- The page follows rolane’s Edition layout: a newspaper masthead with the rail icon,
  latest release link, mobile icon navigation, a pixel landscape and an owl watching paired
  line and region traces, followed by a numbered index. How it works sits beside the report
  preview, install beside quick start, and supported targets beside platform notes. The flow
  uses a pixel-art rail mark on the same canvas as the export and history artwork.
  The masthead resolves the release from GitHub’s latest-release redirect and omits the label
  if the lookup fails or exceeds two seconds. The banner’s paired line and region traces float
  directly over the pine foreground with a left-edge Rolane fade mask and hollow commit
  markers kept within the chart; the banner pulse runs on a twelve-second cycle, and the owl’s
  eyes track only the banner sweep before returning to neutral. Above `64rem` (and outside
  print), full-height left and right side gutters replace row-divider tracks with ambient
  radial washes, ten
  unique depth-tiered source-code minimaps, `0°`/`45°`/`90°` tiered connectors anchored with
  a breathing gap to `<main>` (projecting outward in narrow margins and re-anchoring via
  `ResizeObserver`), knockout glow nodes, and the same Rolane horizontal
  fade mask (softened below `96rem`), all without `url(` references. Reduced motion leaves
  static artwork. Both gutters share a cycle that is a multiple of the banner period, with
  at most two pulses active at once. Each pulse peaks in opacity halfway along its route.
  It follows the system theme and inlines its CSS, script and
  icons (from `assets/icons/`); its pickers are radio buttons. One switches the SwiftPM or LLVM
  export examples together; another shows
  the `covane publish` command for each place history can live. It lists only install
  methods that work.
- Cloudflare adds two scripts at the edge: the Web Analytics beacon, from
  `static.cloudflareinsights.com`, and Bot Fight Mode's JavaScript detections. The
  maintainer accepts both. Rejected: a `no-transform` cache header, which would keep them
  out and end the page's visitor statistics.
- Palette, OKLCH at hue 245 (light / dark): page 97.5% 0.010 / 15% 0.014, surface 100% 0 /
  20% 0.016, code 94% 0.014 / 12% 0.012, border 87% 0.016 / 29% 0.020, text 22% 0.020 /
  93% 0.010, muted 48% 0.020 / 68% 0.018, link 45% 0.115 / 76% 0.095.
- The CI example on the page pins the release that README.md pins; a test keeps them in
  step.
- Installers are read from GitHub's `releases/latest/download` redirect, which also names
  the tag for the `x-covane-release` header. A failed fetch answers 502. Rejected: looking
  the release up through the REST API, whose rate limit left the endpoints without one.
- `node --test site/worker.test.mjs` checks the routes and the page's commands; CI runs it.

Deployment is automatic: Cloudflare Workers Builds, connected to this repository, deploys
the Worker on each push to `main` that touches `site/`. Merging to `main` is the
maintainer's approval. The build settings, kept in the Cloudflare dashboard:

- Production branch `main`, root directory `/`, include paths `site/*`, build cache off.
- Build command `node --test site/worker.test.mjs`: failing Worker tests stop the deploy.
- Deploy command `npx wrangler deploy --config site/wrangler.json`. That file names the
  Worker `covane-site`, its entry module, the custom domain `covane.edudar.dev`, and
  switches production's `workers.dev` URL off, as the live Worker has it. Wrangler
  bundles the imported modules; the Worker has no bindings.

Other branches build too, with the same build command and the preview command
`npx wrangler preview --config site/wrangler.json`, which creates a Preview of the Worker
and posts its `workers.dev` URL on the pull request. Both deploy and preview commands need
`--config`: they run from the repository root, where wrangler finds no config by itself.
The Worker's Preview URL switch (Settings, Domains and Routes) must also be on; the
config's `preview_urls` applies it at the next `wrangler deploy`. The config opts in with
`preview_urls: true` and an empty `previews` block (wrangler preview refuses to run without
one); production stays off `workers.dev` (`workers_dev: false`). A preview serves the same
Worker with no bindings, so nothing else is shared with production.

Cloudflare Access protects the `workers.dev` previews (Workers, Settings, Domains and
Routes, "Previews only"): only the maintainer signs in, and anyone else, crawlers and
`curl` included, gets the Access login page. So the page works in a signed-in browser,
but `/install.sh` from a preview answers with that login page, not the script. Production
at `covane.edudar.dev` stays public, as `curl | sh` needs.

Workers Builds does not wait for GitHub Actions, so the rest of CI gates the deploy only
through the pull request that precedes the merge. Rejected: deploying from GitHub Actions,
which needs a Cloudflare token stored in GitHub; the Builds token stays in Cloudflare.

After a deploy, check that `/`, `/install.sh` and `/install.ps1` answer 200 and another
path 404, that every command on the page works as written, and that the report preview
loads. If Builds is unavailable, `PUT /accounts/{account_id}/workers/scripts/covane-site`
as `multipart/form-data` does the same by hand: a `metadata` part,
`{"main_module":"worker.js","compatibility_date":"2026-01-01"}`, and one
`application/javascript+module` part for each `.js` file in `site/`, named after the file
so that the modules' relative imports resolve.

## Backlog

- Static Linux musl SDK release build so Linux binaries do not depend on host `glibc`
  / `libstdc++` versions.
