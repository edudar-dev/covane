# Plan: report redesign (Coverage, Tests, History, runs without data)

Status: implementation complete; all steps verified. Maintainer visual review pending.

The mockups are full-width static pages in [report-design/](report-design/) (one HTML file
per page and state, sharing `mockup.css`, light and dark through `prefers-color-scheme`);
view them through a local server (`python3 -m http.server` in that folder). Priority **P2**.

## Context

The first real publish works (https://edudar.github.io/covane/ shows the tabs, 99.9%,
204 passing tests), but the look is plain: a small title, one grey summary line, a hidden
history (`tests/` redirects at once), no trend, no per-kind test results, and the failure
page is bare. The maintainer reviewed mockups and settled the design below. Real-Actions
checks of publishing (second run's Change column, the failure page) are paused until the
design lands, so they can be checked on the new look.

## Design decisions

1. **Header, every page.** Project name, short commit and subject, tabs **Coverage /
   Tests / History**. The tab of the current page is marked; source pages mark Coverage
   and show the file path. Omit History when no destination is available, including
   standalone reports. Plain links; no script.
2. **Coverage.** Cards: line coverage with a trend sparkline and the change against the
   baseline, missed lines with change, files with the count of new ones. No tests card
   (coverage first). When the export has branch or condition data a second row of cards
   (branches, conditions: percentage, "x of y", change) and matching table columns
   appear; Swift exports have neither, so they are absent (D4). Table: file/module, bar,
   lines, missed, change; filter field and tier legend stay. Without a baseline the
   change text and column are omitted.
3. **Tests.** Named groups. `--junit` takes an optional label (`--junit unit=a.xml`,
   `--junit smoke=b.xml`, `--junit e2e=c.xml`); an unlabelled file behaves as today. One
   card per group plus an all-groups total; filter chips (All, each group, Failed only)
   and a search field; failures first with their messages, then each group's suites. Any
   failed group fails the run's test status. Chips and search share one row height and
   are vertically centred.
4. **History.** A real page instead of a redirect: inline SVG chart (no script) of line
   coverage, plus branches and conditions when recorded, a red mark where a run has no
   data; list with commit, subject, lines/branches/conditions with change, date. The
   site root still redirects to the newest run's report; `tests/index.html` becomes the
   page. Columns for branches and conditions only when any run recorded them.
5. **Run without data.** The reason (tests failed, did not run, report could not be
   built), a link to the CI run and to the last run that has data; "No earlier run has
   data" when there is none. Header and tabs stay; the Tests tab shows what exists.
6. **Phone width.** Cards two per row, tables drop to the useful columns (file, lines,
   change; commit, subject, lines), tabs on one line, filter chips wrap.
7. **Look.** Quieter type scale and spacing, rounded cards, same CSS-variable light/dark
   scheme in `report.css`. Small progressive-enhancement scripts support table and
   Tests search/filter controls; page content remains readable without scripts.

## Mockups (in `report-design/`)

| File | Shows |
|---|---|
| `coverage-swift.html` | Cards, trend, table, baseline available |
| `coverage-branches.html` | Branch and condition cards and columns (clang), dashes |
| `coverage-first-run.html` | No baseline: no change text or column |
| `source.html` | Source page: header, path, covered/missed/partial lines |
| `tests-passing.html` | Groups unit and smoke, all passed |
| `tests-failing.html` | Groups unit, smoke, e2e with a failure, chips, search |
| `history.html` | Chart with three series and a no-data mark; list with changes |
| `history-lines-only.html` | Swift project: lines only |
| `no-data-*.html` | Tests failed, did not run, report failed, no earlier run |
| `phone-*.html` | Coverage, Tests and History at 375px (framed) |

Each is a complete page at real width (no tiny widgets). Generated implementation
samples are in [samples/](report-design/samples/index.html), including 375px previews.
Run `python3 -m http.server 8765 --directory docs/plans/report-design/samples` from the
repository root and open `http://localhost:8765/` for visual review. Regenerate with
`bash docs/plans/report-design/generate-samples.sh`. The generator validates local
links, assets, fragments, expected states, private paths and localhost responses.

## Commit sequence

Each commit is one logical change (<=250 lines, 350 hard), builds, passes lint, tests and
the x86_64 build. The maintainer authorized proceeding and committing each step.
Interface first, then tests, then code.

The maintainer will review visuals after implementation. Do not retry browser
inspection for each step; generate sample HTML reports covering the redesigned pages
and states at the end for the maintainer to inspect. Code checks remain required.

- [x] Step 1: Docs: the plan, the mockups and DESIGN.md text (D4 columns and cards, D7 history page,
   D8 no-data page, new decision for test groups). Docs-only: no builds.
- [x] Step 2: Header and base styles: tabs with History, commit and subject line, new type and
   spacing in `report.css` (`SiteHeader.swift`).
- [x] Step 3: Coverage cards and table: cards, deltas, the new table, no-baseline variant
   (`IndexPage.swift`, `BaselineComparison.swift`, `ReportTotals.swift`).
- [x] Step 4: Trend series and chart: per-run series from `PublishedRuns`/`RunTotals`, a pure SVG
   sparkline/chart builder in `CovaneCore`, unit-tested; sparkline on the coverage card.
- [x] Step 5: History page: chart, list, no-data rows, no redirect (`HistoryPage.swift`,
   `PublishedLayout.swift`); additive `totals.json` fields only (D5).
- [x] Step 6: Test groups, part 1: `--junit label=file` in `ReportOptions`/`OptionValues`, grouped
   `TestResults`, per-group counts in `totals.json`.
- [x] Step 7: Test groups, part 2: `TestsPage` cards, chips, search, failures first; headline and
   job summary use the group totals.
- [x] Step 8: Run-without-data page: restyle, `--run-url` for the CI link, last-good-run link
   (`UnavailablePage.swift`, `PublishOptions.swift`, `Publisher.swift`).
- [x] Step 9: README, Covane's own CI (labelled `--junit`, `--run-url`), DESIGN.md finished.
- [x] Step 10: Generate sample HTML reports for maintainer visual review: coverage with
   and without baseline, branches/conditions, source, grouped passing/failing tests,
   history and no-data states. Include a sample index and local-server instructions.

Then resume the paused work: push, watch the live site, a second push for the Change
column, a deliberately failing test for the no-data page, release 0.4.0 (only when
told), Twin Panes switch (smoke and end-to-end as groups).

## Open items (settle during implementation, plain default stated)

- Settled: `--junit label=file`; repeated labels merge, distinct labels retain counts.
- Twin Panes' smoke test writes no JUnit: default is a small JUnit writer there, or a
  plain pass/fail group if that is too much.
- Settled: phone-width history omits dates, branches and conditions.
- Settled: Tests on a no-data run shows supplied groups, otherwise an empty state.

## Verification

- Unit tests for each new page part, option, series and chart builder; `swift format lint
  --strict`, `swift test`, `swift build --triple x86_64-apple-macosx15.0` per code
  commit.
- Generate sample HTML reports from this package's own export, the clang fixture
  (branches, conditions) and grouped JUnit results, including history and no-data
  states. The maintainer will inspect light, dark and phone layouts through a local
  server; browser inspection by the implementer is waived for this work.
- After pushing, check the live site and the job summary.
