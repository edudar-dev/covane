# Badges and root redirect

The three badge SVGs and the published site's root page.

### `badges-appearance` · The three badges render their plate, labels and values

- Status: gap
- Spec: [Coverage badges](../../../docs/spec/report-ui.md#coverage-badges)
- Given: badge.svg, badge-lines.svg and badge-regions.svg of a published run
- When: each is opened or shown as an image
- Then: the navy plate, logo tile, labels, divider, percentages and rule fit the badge

### `badges-fixed-look` · Badges ignore the theme and project appearance

- Status: gap
- Spec: [Coverage badges](../../../docs/spec/report-ui.md#coverage-badges)
- Given: a project with custom colours, hue and icon
- When: a badge is shown with a light and a dark colour scheme
- Then: it looks the same both times and uses none of the project's appearance

### `badges-no-data` · A badge without data says so in grey

- Status: gap
- Spec: [Coverage badges](../../../docs/spec/report-ui.md#coverage-badges)
- Given: a published site whose metric has no data
- Then: the badge renders `no data` in neutral grey

### `badges-tier-colours` · Badge values take the dark tier colours

- Status: swift-owned
- Spec: [Coverage badges](../../../docs/spec/report-ui.md#coverage-badges)
- Given: configured thresholds
- Then: values and rules use the dark theme's tier tokens

### `root-redirect-navigation` · The site root leads to the newest run with coverage

- Status: gap
- Spec: [Published site layout](../../../docs/spec/publishing-and-ci.md#published-site-layout)
- Given: a published site
- When: the root page is opened
- Then: the browser lands on that run's Coverage page without scripts

### `root-redirect-fallback` · The root page links the report if it does not redirect

- Status: gap
- Spec: [Published site layout](../../../docs/spec/publishing-and-ci.md#published-site-layout)
- Given: a browser that does not follow the refresh
- When: the fallback link is followed
- Then: it opens the same run
