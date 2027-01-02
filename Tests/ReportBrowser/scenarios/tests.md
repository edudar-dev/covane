# Tests page

Summaries, group tabs, filters, suites, failures and the slowest tests.

### `tests-group-tabs` · Group tabs swap the summary

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: several groups with a baseline and hostile messages
- When: the tabs are pressed
- Then: the summary shows that group's counts, elapsed time and changes, only measured
  groups show a time, and hostile text stays inert

### `tests-filters` · Failed only and search narrow the suites

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: collapsed suites
- When: suite and case names are searched and Failed only is checked
- Then: matching rows and their folders show, and empty results say whether nothing
  matched or all tests passed

### `tests-slowest-links` · Slowest test links reveal and focus their row

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: a slow test in a collapsed suite
- When: its link or address is followed, including under filters or another group
- Then: folders open, the row is focused and highlighted, only what hides it is cleared,
  and failure anchors open nothing

### `tests-empty-run` · An empty run shows its message alone

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: a run without test cases
- Then: the page says no results, with no summary or suite list

### `tests-passing-run` · A passing run opens its first path

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: all tests passing and no elapsed time
- Then: no failures or elapsed figure show and only the first nonempty path is open

### `tests-incomplete-run` · Incomplete coverage drops changes on Tests

- Spec: [Coverage page notices](../../../docs/spec/report-ui.md#coverage-page)
- Given: a run whose tests failed
- Then: no baseline changes and no incomplete notice show

### `tests-script-disabled` · Tests stay usable without scripts

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: JavaScript disabled
- Then: every group summary shows, the rail does not stick, filters are hidden and failure
  links work

### `tests-failures-rail` · Failures wrap and the rail sticks only when it fits

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: long failure output and a group with a tall summary
- When: the page is scrolled wide and then shown below 1360 px
- Then: output wraps, empty details are omitted, a fitting rail sticks, a tall one scrolls,
  and narrow pages stack the summary without the slowest list

### `tests-theme-layout` · Tests lays out in both themes

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: wide and phone widths in light and dark
- Then: nothing overflows, failures fit and the All tab is at least 44 px

### `tests-row-order` · Rows put time first until phone width

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: a suite row at 571 and 570 px
- Then: time precedes the name on wide screens and aligns right on phones

### `tests-failure-pixels` · A failure block matches its baseline

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: the pinned container, a wide viewport, light or dark
- Then: the block matches the reviewed screenshot

### `tests-filter-nested` · Filtering keeps the folders of a matching case

- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: a failing case beside a passing child suite
- When: it is searched for or Failed only is checked
- Then: its collapsed ancestors reopen and the passing suite hides

### `tests-case-details` · Inline case details disclose cleanly

- Spec: [Test metadata](../../../docs/spec/tests-and-history.md#test-metadata-covane-junit-properties)
- Given: rows with `covane.*` metadata (including a failing row, a fallback cue, and a
  plain row)
- When: disclosures are toggled, failure links are clicked, metadata is searched, and
  scripts are off
- Then: disclosures align under the name column in both themes and on phones, failed
  links stay independent, metadata matches search, and plain rows add no markup

### `tests-touch-targets` · Every Tests control fits coarse pointers

- Status: gap
- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: a coarse pointer
- Then: every group tab, Failed only and search are at least 44 px touch targets

### `tests-controls-wrap` · Controls wrap on phones

- Status: gap
- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: 570 px and below
- Then: controls wrap without overflow and the search takes a full row

### `tests-hero-scale` · Summary figures scale on small phones

- Status: gap
- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: 405 px and below
- Then: hero figures shrink, totals and changes wrap and units stay half their size

### `tests-suite-order` · Suites nest and sort by name

- Status: swift-owned
- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: `::` and `.` separated suite names
- Then: they nest, packages list before suites and everything sorts by name

### `tests-slowest-ranking` · The five longest tests are listed

- Status: swift-owned
- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: cases with tied, missing and skipped times
- Then: at most five ranked times show, ties by suite and name
