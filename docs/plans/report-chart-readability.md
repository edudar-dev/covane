# Plan: report header and chart readability

Status: in progress. Priority P3. Changes are sequential and committed separately.

## Shared context

The maintainer's visual review found redundant Tests and History header summaries,
and a History chart whose runs, percentages and metric identities are hard to read.
Remove the Tests header count sentence because the cards already carry those counts.
Remove the History commit-count sentence; retain navigation and available run details.
Keep empty Tests messaging and accessible page titles.

Give the full History chart percentage-axis labels/grid guides and visible markers for
recorded run values. Label a bounded selection of horizontal commit ticks, retaining
all points and identifying individual runs and values through accessible SVG titles.
Associate each metric name with a matching colour swatch (and a distinct line style
where useful). Keep no-data marks grey. Preserve current scale fitting, chronology,
missing-data handling and compact Coverage sparklines. Keep dense histories and phone
width legible without crowding labels or changing the metrics.

Follow AGENTS.md and DESIGN.md. Use test-first focused checks followed by strict lint,
full tests and the Intel build. Regenerate and validate samples; the maintainer reviews
visuals through localhost. No browser automation or push. Do not change original
mockups. Generated files are exempt from the changed-line limit.

## Checklist

- [x] Remove redundant Tests and History header summary sentences. Targets:
  TestsPage.swift, HistoryPage.swift, relevant tests, DESIGN.md and generated samples.
- [ ] Add readable History chart axes, run markers and a keyed metric legend. Targets:
  CoverageTrend.swift, HistoryPage.swift, SiteStylesheet.swift, tests, DESIGN.md and
  generated samples. Together it passes the line limit, so it is three commits:
  - [x] Markers on every recorded value, with titles naming the run and numbers.
  - [ ] Percentage axis with grid guides, replacing the scale text, and up to four
    commit labels. They are HTML beside the SVG, so they keep their size on a phone.
  - [ ] Legend with a colour swatch per metric. Line styles stay solid, since dashes
    already mean a gap.
