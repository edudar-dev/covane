# Shared chrome and theme

Masthead, tabs, commit line, footer, notices and project appearance on every page.

### `shared-tab-navigation` · Tabs and notices work under a nested base path

- Spec: [Shared header](../../../docs/spec/report-ui.md#shared-header-commit-line-and-footer)
- Given: an earlier run of a published site with two runs, served below a base path
- When: the Coverage, Tests, History and Source pages are visited through links
- Then: the current tab is marked, links stay inside the site, the masthead does not move,
  and only the earlier run says it is not the latest commit

### `shared-not-latest-failures` · Not-latest notice with odd or missing latest.json

- Spec: [Coverage page notices](../../../docs/spec/report-ui.md#coverage-page)
- Given: an earlier run
- When: latest.json names a run without coverage, names an unsafe folder, is missing, or
  cannot be fetched
- Then: the notice gives the unavailable reason in the first case and stays hidden in the
  others, without page errors

### `shared-latest-folder-paths` · Latest folder matches any form of the page address

- Spec: [Coverage page notices](../../../docs/spec/report-ui.md#coverage-page)
- Given: the latest run
- When: it is opened with a trailing slash or a URL-encoded folder name
- Then: the not-latest notice stays hidden

### `shared-project-settings` · Project settings theme the report and titles stay readable

- Spec: [Thresholds and theme](../../../docs/spec/report-ui.md#thresholds-and-theme)
- Given: a report with a long title, colour overrides, custom thresholds and a custom icon
- When: it is shown in light and dark at wide, phone and very narrow widths
- Then: the overrides apply, the legend names the thresholds, the icon is the masthead
  image and favicon, the tabs keep accessible names while the header fits them, and
  hostile header text stays inert

### `shared-themed-chrome-layout` · Themed header and footer lay out in both themes

- Spec: [Shared header](../../../docs/spec/report-ui.md#shared-header-commit-line-and-footer)
- Given: the themed report
- Then: at wide and phone widths in light and dark, header, content and footer do not
  overlap or overflow, and the footer links the project website

### `shared-tab-touch-targets` · Header tabs fit coarse pointers

- Spec: [Thresholds and theme](../../../docs/spec/report-ui.md#thresholds-and-theme)
- Given: a report with Coverage, Tests and History tabs and a coarse pointer
- When: it is shown at wide, phone and narrow icon widths
- Then: every header tab is at least 44 by 44 px, stays within the header, and narrow
  headers fit in icon mode without page overflow

### `shared-masthead-title` · Masthead title scales and does not stick

- Status: gap
- Spec: [Shared header](../../../docs/spec/report-ui.md#shared-header-commit-line-and-footer)
- Given: any page with a header
- When: it is shown at wide and phone widths and scrolled
- Then: the serif title is 36 to 51 px, down to 28 px on phones, and the masthead scrolls
  away with the page

### `shared-commit-line` · Commit line shows revision, subject and local build time

- Status: gap
- Spec: [Shared header](../../../docs/spec/report-ui.md#shared-header-commit-line-and-footer)
- Given: a report with a commit and subject
- When: it is shown above and at 710 px and below
- Then: revision, subject and the viewer's local time share a centred line over a double
  rule, and the subject follows the revision and time on narrow screens

### `shared-custom-icon-image` · Custom icon renders and the footer logo stays

- Status: gap
- Spec: [Thresholds and theme](../../../docs/spec/report-ui.md#thresholds-and-theme)
- Given: a report with a custom SVG icon
- Then: the masthead image decodes and displays, and the footer still shows Covane's logo

### `shared-custom-tier-thresholds` · Custom thresholds move the tier colours

- Status: gap
- Spec: [Thresholds and theme](../../../docs/spec/report-ui.md#thresholds-and-theme)
- Given: a report with high and medium thresholds other than 90% and 75%
- Then: figures and bars take the tier colour that those boundaries give their share

### `shared-tier-role-colours` · Project tier colours replace the tier tokens

- Status: gap
- Spec: [Project colours](../../../docs/spec/report-ui.md#project-colours)
- Given: a report with light and dark high, partial and low colours
- Then: figures, bars, source tints and Tests pass and fail marks use them in each theme

### `shared-change-role-colours` · Project change colours mark increases and decreases

- Status: gap
- Spec: [Project colours](../../../docs/spec/report-ui.md#project-colours)
- Given: a report with a baseline and increase and decrease colours
- Then: favourable changes use the increase colour and unfavourable ones the decrease
  colour

### `shared-series-role-colours` · Project series colours reach charts and sparklines

- Status: gap
- Spec: [Series colours](../../../docs/spec/report-ui.md#series-colours)
- Given: a report with lines, regions, branches and conditions colours
- Then: the History chart, its legend and the Coverage sparklines use each metric's colour

### `shared-series-colour-choice` · Unset series colours are chosen to stay apart

- Status: swift-owned
- Spec: [Series colours](../../../docs/spec/report-ui.md#series-colours)
- Given: project colours that clash with default series colours
- Then: the report picks candidates that stay apart, including under colour blindness

### `shared-tinted-page-tiers` · Tiers are fitted to tinted pages

- Status: gap
- Spec: [Tinted pages](../../../docs/spec/report-ui.md#tinted-pages)
- Given: a report whose light or dark page colour has OKLCH chroma above 0.02
- Then: unset tiers render in fitted colours on that theme only

### `shared-touch-targets` · Coverage, Source and History controls fit coarse pointers

- Status: gap
- Spec: [Thresholds and theme](../../../docs/spec/report-ui.md#thresholds-and-theme)
- Given: a coarse pointer
- Then: column headings, the Compact checkbox, gap buttons and History pager and legend
  controls are at least 44 px touch targets
