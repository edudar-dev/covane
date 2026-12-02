# Plan: regions on equal terms with lines

Status: in progress. Priority P2. Commits are sequential, each reviewed on
its own.

## Context

[regions-coverage.md](regions-coverage.md) added regions as a secondary metric, beside
branches and conditions. Lines and regions are equally important: the index gives lines a
large card with a trend, a missed-count card and three table columns, but regions one card
and one column.

## Decisions

1. **Lines and regions are shown the same way** wherever the export has regions: share,
   missed count and change since the baseline, on cards, table rows, source page headers
   and the job summary.
2. **Missed replaces covered of total** in the Regions columns, as for lines. The cards
   and source headers still give covered of total for both.
3. **Branches and conditions stay secondary**, as they are today.
4. **Without region data** the pages and summary look as they did before regions.
5. **The index table has a normal and a compact view,** chosen on the page. Normal gives
   lines and regions three columns each; compact gives each metric one.
6. **One bar per row shows the module's or file's overall state:** the mean of the shares
   of the metrics that row has, branches and conditions included, so each counts equally.
   Rejected: pooling covered and total counts, which mixes units and lets the metric
   with the most items decide; the worst metric, which hides how the others stand.
7. **No new command-line options and no `totals.json` change.** It already records each
   run's, module's and file's regions, from which missed counts and changes follow.

## Behaviour

Index cards:

```
| Line coverage        sparkline | Region coverage      sparkline |
| Missed lines | Missed regions | Files                          |
```

Nothing new is added for branches or conditions: the coverage Covane reports in practice
has neither. Their existing cards and columns stay as they are, shown only where an export
has them.

Index table, normal view, with a heading over each metric's group:

```
                          ------- Lines --------   ------ Regions -------
File          Overall     Cover  Missed  Change    Cover  Missed  Change
```

Compact view, one column per metric, the change beside the share as in the History:

```
File          Overall     Lines            Regions
```

- The bar's length is the overall share and its colour that share's tier (D4's limits,
  which a mean exactly on them reaches). Pointing at it names the overall share and each
  metric's. A metric the row lacks stays out of its mean.
- A **Compact** checkbox beside the filter switches views. Normal is the default, and the
  browser remembers the choice for later reports. Without scripts the table is normal.
- Every value shown sorts, the bar included. In compact view a metric column sorts by its
  share.
- Region changes read like line changes, for modules and files, `new` when the baseline
  has no regions for that row. A row without region data shows a dash in each cell.
- Branches and Conditions follow in both views, one column each, as today.
- Narrow windows drop the bar. Phones are always compact, without the bar, and have no
  checkbox.
- Source page header: lines and regions each read share, covered of total and missed;
  partly covered stays with lines.
- Job summary module table: `Line coverage, Change, Missed, Lines, Region coverage,
  Change, Missed, Regions`. This changes the Markdown output: `Regions` becomes a count,
  as `Lines` is, and its share moves to `Region coverage`.
- History: the table and chart already treat both alike. Phones keep the Regions column,
  and the Branches and Conditions headings are hidden there with their cells (a bug
  today).

## Commits

- [x] 1. Show missed regions and region changes in index rows, sortable.
  BaselineComparison, IndexPage; DESIGN.md D4 and D6; README.
- [x] 2. Make the row bar show the overall state, sortable, with its tooltip.
  ReportTotals, IndexPage; D4; README.
- [x] 3. Group the index columns under Lines and Regions, at all three widths.
  IndexPage, SiteStylesheet; D4.
- [x] 4. Add the compact view and make it the phone layout. IndexPage, SiteStylesheet;
  D4; README.
- [x] 5. Pair the cards: a region trend and a Missed regions card. CoverageTrend,
  IndexPage, SiteStylesheet; D4.
- [x] 6. Match the source page header and job summary. SourcePage, JobSummary; D3, D4 and
  D6; README.
- [ ] 7. Fix the history table at phone width: its own commit for the hidden headings,
  then keep Regions there. HistoryPage, SiteStylesheet; D7.
- [ ] 8. Regenerate the samples and extend `verify-samples.py`.

## Verification

Each commit: focused failing tests first, then strict lint, `swift test` and the Intel
build. After commits 1 to 7: run the built `covane` on this package's export, compare the
missed regions with `llvm-cov report`, and check changed pages through a local web server
in both themes, at phone width and in a narrow window.
