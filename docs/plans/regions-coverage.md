# Plan: region coverage

Status: done. Priority P2. Commits are sequential, each reviewed on its own.

## Context

Covane reports lines, and branches and MC/DC conditions where the export has them. Swift
exports have neither of the last two, but they do count regions, as `llvm-cov report`
shows. Add region coverage to the pages, `totals.json`, the job summary and the history.

## Decisions

1. **Numbers come from each file's `summary.regions`** (`count`, `covered`) in the
   export, which `-skip-functions` keeps. This is an exception to D2's rule of leaving
   llvm-cov's summaries out: the double counting there is about lines. Checked on this
   package's own export (28 files, 776 of 794 covered): the summaries add up to
   llvm-cov's total, and counting region-entry segments gives the same per file.
   Rejected: counting segments, since llvm-cov merges regions that start at one place
   and combines template instantiations before it counts.
2. **A file without a summary, or with 0 regions, has no region data**, as for branches:
   a dash beside files that have it, and no trace of regions when none do. A summary
   with the wrong shape fails decoding.
3. **No new options.** Regions appear whenever the export has them.

## Behaviour

- `totals.json`: optional `regions` (`covered`, `total`) on the run, each module and
  each file; `formatVersion` stays `1` (D5).
- Index: a **Region coverage** card, first in the second card row, with covered of total
  and the change against the baseline (`new` when the baseline has no regions). A
  **Regions** column after Change and before Branches, dropped at phone width. The
  second row fits one to three cards. Swift reports gain this row.
- Source page: the header totals add the region percentage and covered of total. No new
  per-line marks; never-run regions are already underlined.
- Job summary: a `Region coverage` total line with its baseline change, and a Regions
  percentage as the last column of the module table, so existing columns don't move.
  Branches and conditions stay left out (D4).
- History: a Regions column after Lines with the change from the previous run, a chart
  series in the accent colour, and its legend entry. Runs recorded before this show a
  dash and no points.
- The chart's axis fits only the series it plots. Today the lines-only sparkline's axis
  also takes in branches and conditions; with regions on every Swift report that would
  flatten it.

## Commits

- [x] 1. Decode region summaries and record them in `totals.json`. CoverageExport,
  ReportTotals, RunTotals, CoverageSite; DESIGN.md D2 and D5; README.
- [x] 2. Show regions on the index: card, column and baseline change. IndexPage,
  BaselineComparison, SiteStylesheet; D4 and D6; README.
- [x] 3. Add regions to the job summary and source page headers. JobSummary,
  SourcePage, CoverageSite; D3, D4 and D6; README.
- [x] 4. Chart and list regions in the history, fitting each chart's axis to its own
  series. CoverageTrend, HistoryPage, SiteStylesheet; D4 and D7; README.
- [x] 5. Regenerate the report samples, adding region summaries to the native sample in
  `render-samples.swift`, dropping its made-up branch and condition data (the coverage
  Covane reports in practice has neither yet), and checks to `verify-samples.py`.
  Generated files don't count toward the line limit.

## Verification

Each commit: focused failing tests first, then strict lint, `swift test` and the Intel
build. After commits 1 to 4: run the built `covane` on this package's export, compare
the totals with `llvm-cov report`, and check changed pages through a local web server in
both themes and at phone width.
