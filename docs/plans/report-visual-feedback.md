# Plan: report visual feedback

Status: in progress. Priority P3. Two sequential changes, committed separately.

## Shared context

The maintainer reviewed generated reports and requested two visual corrections.
Group choices (All/unit/smoke/e2e) are mutually exclusive, whereas Failed only is an
independent toggle. Render Failed only as a labelled checkbox, separated visually from
those choices, retaining combined group/search filtering and keyboard accessibility.
No-data history marks communicate absent coverage, so use the neutral muted grey in
both themes and update the legend accordingly. Actual failures keep their colours.

Keep changes limited to these requests. Follow AGENTS.md and relevant DESIGN.md
sections. Use test-first checks, then strict lint, full tests and the Intel build.
Regenerate and validate the HTML samples for each change; the maintainer reviews
visuals through the existing localhost server. Do not use browser automation or push.
Generated samples are exempt from the changed-line limit. Preserve original mockups.

## Checklist

- [x] Distinguish Failed only as a checkbox toggle in Tests, preserving group/search
  filtering. Targets: TestsPage.swift, SiteStylesheet.swift, their tests, DESIGN.md and
  generated samples.
- [ ] Make no-data chart markers neutral grey and update the legend. Targets:
  SiteStylesheet.swift, HistoryPage.swift, relevant tests, DESIGN.md and generated samples.
