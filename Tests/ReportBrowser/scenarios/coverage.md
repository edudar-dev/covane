# Coverage page

Hero figures, counts, the files table, the side rail and responsive columns.

### `coverage-sort-siblings` · Sort siblings and keep folders first for File

- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: nested folders with missing values
- When: the File, Lines, Missed, Regions and Change headings are pressed
- Then: File keeps folders first, the others sort folders and files together, and rows
  without a value stay last

### `coverage-sort-fallback` · A hidden sort column falls back to its percentage

- Spec: [Regions](../../../docs/spec/report-ui.md#regions)
- Given: a table sorted by Missed, Overall or Change
- When: Compact or a narrow viewport hides the column
- Then: the matching percentage column takes over the sort

### `coverage-filter-tree` · Filter a collapsed tree without browser storage

- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: collapsed folders and blocked storage
- When: a path, an unknown name and then a blank query are typed
- Then: matching branches open, "No matching files" is announced, and clearing restores
  the earlier disclosure

### `coverage-persist-disclosure` · Disclosure and Compact survive reload and navigation

- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: two reports
- When: folders are toggled, Compact is checked, and the page is reloaded or left
- Then: folders persist for their report only, a search does not change them, and Compact
  applies everywhere with tighter rows and no missed counts

### `coverage-extra-metrics` · Regions, branches and conditions appear when recorded

- Spec: [Branches and Conditions](../../../docs/spec/report-ui.md#branches-and-conditions)
- Given: a report with regions, branches, conditions and earlier runs
- Then: both hero figures have sparklines without dots, counts and extra figures show,
  missing values are dashes or `new`, bars name their Overall parts, the rail scrolls
  away, and the legend is visually hidden at 710 px

### `coverage-incomplete-notice` · Incomplete coverage says so and omits changes

- Spec: [Coverage page notices](../../../docs/spec/report-ui.md#coverage-page)
- Given: a run whose tests failed, with and without a Tests page
- Then: a notice counts the failures and links the Tests page when there is one, no Change
  column shows, and a hostile title stays inert

### `coverage-theme-layout` · Rich coverage lays out in both themes

- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: a report with every metric
- Then: at wide and phone widths in light and dark, nothing overflows or overlaps and the
  filter sits above the columns

### `coverage-script-disabled` · Coverage stays readable without scripts

- Spec: [Static site layout](../../../docs/spec/report-ui.md#static-site-layout)
- Given: JavaScript disabled on a phone
- Then: tab labels and UTC time show, script controls are hidden, the first folder is open
  and hostile header text stays inert

### `coverage-baseline-notice` · A failed baseline lookup is announced

- Spec: [Coverage page notices](../../../docs/spec/report-ui.md#coverage-page)
- Given: a report without a baseline, branches or conditions
- Then: the notice says the baseline could not be loaded and no branch figures show

### `coverage-rail-beside-files` · The summary is a side rail from 1360 px

- Spec: [Side rail](../../../docs/spec/report-ui.md#side-rail)
- Given: a 1360 px wide viewport
- Then: the summary sits beside the files table with the notice above both

### `coverage-rail-stacked` · The summary is above the files below 1360 px

- Spec: [Side rail](../../../docs/spec/report-ui.md#side-rail)
- Given: a 1359 px wide viewport
- Then: the notice, summary and counts sit above the files table

### `coverage-phone-rows` · File rows stay readable on a phone

- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: a 390 px wide viewport
- Then: file names and percentages show side by side without page overflow

### `coverage-rail-sticky` · The rail stays in view on a tall viewport

- Spec: [Side rail](../../../docs/spec/report-ui.md#side-rail)
- Given: a wide viewport at least 720 px tall and no branch figures
- When: the page is scrolled
- Then: the summary and counts stay in view

### `coverage-rail-short-viewport` · The rail scrolls away on a short viewport

- Spec: [Side rail](../../../docs/spec/report-ui.md#side-rail)
- Given: a wide viewport 719 px tall
- When: the page is scrolled
- Then: the summary scrolls with the page

### `coverage-wide-light-pixels` · Wide light coverage matches its baseline

- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: the pinned container, a wide viewport and the light theme
- Then: the first screen matches the reviewed screenshot

### `coverage-phone-dark-pixels` · Phone dark coverage matches its baseline

- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: the pinned container, a phone viewport and the dark theme
- Then: the first screen matches the reviewed screenshot

### `coverage-filter-touch-size` · File filter uses 16 px text on coarse pointers

- Spec: [Thresholds and theme](../../../docs/spec/report-ui.md#thresholds-and-theme)
- Given: the coverage page with a coarse pointer and with a fine pointer
- Then: the file filter computes to at least 16 px on coarse pointers and keeps 14 px on
  fine pointers

### `coverage-columns-lines-regions` · Line and region columns hide in stages

- Status: gap
- Spec: [Regions](../../../docs/spec/report-ui.md#regions)
- Given: a report with lines and regions only
- When: the width crosses 810, 710 and 570 px
- Then: bars, missed counts and changes hide in that order

### `coverage-columns-branches` · Columns hide around the rail with branch metrics

- Status: gap
- Spec: [Regions](../../../docs/spec/report-ui.md#regions)
- Given: a report with branches or conditions
- When: the width crosses 1599, 1360, 1040, 900, 710 and 570 px
- Then: bars hide from 1360 to 1599 px and at 1040 px and below, missed counts at 900 px,
  changes at 710 px, and branch and condition columns at 570 px

### `coverage-lines-only` · A report without regions shows line coverage alone

- Status: gap
- Spec: [Regions](../../../docs/spec/report-ui.md#regions)
- Given: an export without region counts
- When: the page is shown from wide to phone widths
- Then: no region figures or columns show and each bar shows its line share

### `coverage-hero-narrow` · Charts drop below the figures on phones

- Status: gap
- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: a report with sparklines and counts
- When: the width crosses 570 px
- Then: sparklines move below their figures while the metrics stay side by side, and count
  labels sit centred under their values

### `coverage-sort-overall` · Overall sorts by the mean share

- Status: gap
- Spec: [Regions](../../../docs/spec/report-ui.md#regions)
- Given: rows with differing Overall means
- When: the Overall heading is pressed
- Then: siblings order by that mean in each direction

### `coverage-sticky-headings` · Column headings stay in view while rows scroll

- Status: gap
- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: a long expanded module
- When: the page is scrolled
- Then: the column headings stay at the top and the module and file rows scroll under them

### `coverage-row-styling` · Only bars and percentages take tier colours

- Status: gap
- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: the files table
- When: a row is hovered
- Then: rows carry no tier colour, the row highlights and the file name is underlined

### `coverage-bar-width` · Bars take the spare width of a wide table

- Status: gap
- Spec: [Side rail](../../../docs/spec/report-ui.md#side-rail)
- Given: wide tables with and without change and branch columns
- Then: the bar is as wide as the name column, or two-thirds as wide beside extra columns

### `coverage-sparkline-path` · Sparklines plot each measured segment

- Status: swift-owned
- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: published runs with missing data
- Then: each run of two or more points is a monotone curve and single points are not drawn
