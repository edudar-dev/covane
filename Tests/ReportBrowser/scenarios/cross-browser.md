# Cross-browser and real report

The focused WebKit checks and the smoke pass over Covane's own report.

### `webkit-sticky` · The rail and gap bar stick in WebKit

- Spec: [Side rail](../../../docs/spec/report-ui.md#side-rail)
- Given: WebKit on a wide viewport
- When: Coverage and a source page are scrolled
- Then: the rail and the gap bar stay in view

### `webkit-source-keys` · Gap keys and focus work in WebKit

- Spec: [Source page](../../../docs/spec/report-ui.md#source-page)
- Given: WebKit and a file with gaps
- When: n, p and Enter on the focused Next button are pressed
- Then: the target moves with the count and the button keeps focus

### `webkit-disclosure` · Disclosures toggle and persist in WebKit

- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: WebKit
- When: a Coverage folder and a Tests suite are toggled and Coverage is reloaded
- Then: both toggle and the folder stays open

### `smoke-real-report` · Covane's own report navigates cleanly

- Spec: [Static site layout](../../../docs/spec/report-ui.md#static-site-layout)
- Given: a report from this package's real coverage, both themes, wide and phone
- When: Coverage, a source file and Tests are followed
- Then: each page renders without overflow or errors

### `webkit-history-chart` · History pointer and keys work in WebKit

- Status: gap
- Spec: [History](../../../docs/spec/tests-and-history.md#history-covane-history)
- Given: WebKit and a paginated history
- When: the chart is pointed at, clicked and stepped with keys
- Then: preview, selection and table behave as in Chromium

### `webkit-tests-reveal` · Tests filtering and reveal work in WebKit

- Status: gap
- Spec: [Tests page](../../../docs/spec/tests-and-history.md#tests-page)
- Given: WebKit and collapsed suites
- When: filters and a slowest test link are used
- Then: rows filter, folders open and the target is focused

### `webkit-header-fit` · Header tabs fit in WebKit

- Status: gap
- Spec: [Shared header](../../../docs/spec/report-ui.md#shared-header-commit-line-and-footer)
- Given: WebKit, a long title and narrowing widths
- Then: the subtitle hides, the title wraps and icons replace labels in turn
