# History page

Chart, selection, flags, date labels, the runs table and its pagination.

### `history-links` · Tabs, run rows, readout and test cells lead to their runs

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: a long history whose newest run has no coverage
- When: tabs, a test cell and the readout commit are followed
- Then: History is current and each link opens the matching run

### `history-hover-engage` · Hovering previews and resting selects

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: a paginated history
- When: the pointer passes over, leaves, rests on or clicks the chart
- Then: a preview shows without turning the page, a rest or click selects and turns it,
  and leaving keeps only an engaged selection

### `history-keyboard` · Keys step through runs from the pointed one

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: the pointer over a run
- When: Left, Home and End are pressed
- Then: the selection and table follow, and a pending pointer rest is cancelled

### `history-paging-flags` · Paging, the highlight band and flag selection agree

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: a paginated history
- When: Older, Newer, a chart flag and table rows are used
- Then: the band marks the visible runs, a flag turns to its run, and rows sliding under
  a still pointer do not take the selection

### `history-legend-axis` · Legend checkboxes hide series and refit the axis

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: a history with all four metrics
- When: series are unchecked and checked again
- Then: series hide, the axis refits to the visible ones, keeps its labels when none are
  left, and returns when all are back

### `history-row-states` · Ties, partial, unavailable and absent metrics read apart

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: runs with tied times, partial coverage, no coverage and missing metrics
- Then: ties order by folder, partial runs say so and are skipped by changes, reasons span
  the columns, missing values are dashes and hostile subjects stay inert

### `history-single-run` · A single commit draws without band or flags

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: one run
- When: the chart is pointed at and clicked
- Then: the readout names the run, no band, flags or scales exist, and no error occurs

### `history-date-labels` · Date labels mark days without colliding

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: runs over many days
- When: the width changes between wide and phone
- Then: one label per day stays inside the chart, at least 8 px apart

### `history-flags` · Flags mark moves of a point or more

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: moves below, at and above one point
- When: the width changes and Lines is hidden
- Then: only moves of a point or more are flagged, flags stack without overlap and stay,
  and a history without moves has no flag strip

### `history-gaps-ticks` · Gaps, islands, hover rings and rail ticks differ

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: leading, interior and trailing runs without complete coverage
- Then: only interior gaps get dashed bridges, every commit has a rail tick, and hovering
  shows a dot, a hollow ring or no marker to match

### `history-page-fit` · The table pages to the viewport height

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: a selected old run
- When: the window is made shorter and taller and the page is shown again
- Then: controls appear only when runs do not fit, with at least ten rows, and the
  selected run stays visible

### `history-theme-layout` · History lays out in both themes

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: wide and phone widths in light and dark
- Then: nothing overflows, phones keep lines and regions and show partial notes and
  reasons under the message

### `history-chart-pixels` · The dense chart matches its baseline

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: the pinned container, a wide viewport, light or dark
- Then: the chart matches the reviewed screenshot

### `history-viewer-timezone` · Days follow the viewer's time zone

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: a viewer west of UTC and runs around midnight
- Then: date labels and row times group by the viewer's day

### `history-script-disabled` · History works without scripts

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: JavaScript disabled
- Then: the chart and every row show without pagination, legend checkboxes still hide
  series and run links work

### `history-flag-touch-targets` · Flags fit coarse pointers

- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: a touch phone
- Then: a delta flag is at least 44 px in each direction

### `history-row-focus` · Focusing a row highlights its run

- Status: gap
- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: the runs table
- When: a link in a row takes keyboard focus
- Then: the chart highlights that run

### `history-column-stages` · Narrower widths hide columns in stages

- Status: gap
- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: a history with every column
- When: the width steps down from wide to phone
- Then: date, tests, changes, branches and conditions hide in stages

### `history-column-widths` · Column widths hold across pages

- Status: gap
- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: rows with differing content on different pages
- When: the page is turned
- Then: every column keeps its width and the message takes the remaining space

### `history-test-cells` · Grouped test counts wrap between groups

- Status: gap
- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: runs with several test groups, some failed
- Then: failed groups are highlighted, lines break between groups and separators stay at
  a line's end or start

### `history-chart-geometry` · The chart's axis, spacing and crossings are computed

- Status: swift-owned
- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: runs with several metrics
- Then: the axis keeps a minimum span, runs fill the width and higher series mask lower
