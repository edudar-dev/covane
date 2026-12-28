# No-data pages

Runs without coverage.

### `unavailable-reason-links` · Placeholder cards, reason, failures and next steps

- Spec: [No-data page](../../../docs/spec/report-ui.md#no-data-page)
- Given: a failed run with a CI address and an earlier run with coverage
- Then: both cards say no data, the reason is the heading, failures look as on Tests, and
  links lead to the test results, CI run and last run with coverage

### `unavailable-escaped-reason` · Hostile reasons and titles stay literal

- Spec: [No-data page](../../../docs/spec/report-ui.md#no-data-page)
- Given: a run without tests or an earlier run, with markup in reason and title
- Then: both show as text, the page says no earlier run has data, and Tests gives the
  reason for having no results

### `unavailable-theme-layout` · No-data pages lay out in both themes

- Spec: [No-data page](../../../docs/spec/report-ui.md#no-data-page)
- Given: wide and phone widths in light and dark
- Then: the cards sit beside the reason when wide and above it on phones, without overflow

### `unavailable-script-disabled` · No-data pages work without scripts

- Spec: [No-data page](../../../docs/spec/report-ui.md#no-data-page)
- Given: JavaScript disabled
- Then: reason and failures show and the test results link works
