# Report Browser Tests

Development-only TypeScript Playwright Test suite for generated Covane reports.
Playwright verifies rendered layout, presentation, and interaction; Swift unit tests own
coverage calculations, escaping, fidelity, privacy, data formats, and palette tokens.
`swift test` stays independent of Node.

## Setup

```bash
cd Tests/ReportBrowser
npm ci
npx playwright install chromium
```

To run the optional cross-engine WebKit pass locally as well:

```bash
npx playwright install webkit
```

## Run locally

Build `covane`, generate the fixture site with fixed date/revision/locale/timezone,
serve it read-only on a free loopback port, and run all Chromium checks:

```bash
npm test
```

Run a focused test, headed debugging, or typecheck:

```bash
npm test -- --grep "1360x900"
npm run test:headed -- --grep "short viewport"
npm run typecheck
```

Run against an existing generated directory (for example a disposable CSS-edit copy):

```bash
REPORT_SITE_DIR=/path/to/site npm test
```

## Real-report smoke pass

Run a separate smoke pass against Covane's own real `llvm-cov export` served on
`127.0.0.1:0`, following Coverage, Source, and Tests links in both light and dark themes
at wide (`1360x900`) and phone (`390x844`) widths without pinning changing totals or
pixels:

```bash
npm run test:smoke
```

Useful options:

- `--skip-tests`: reuse the existing `.build` coverage profile instead of running
  `swift test --enable-code-coverage` first.
- `--export <file>` (with optional repeatable `--junit <label=path>`): generate from an
  existing `llvm-cov export` JSON file.
- `--site <dir>` (or `REPORT_SITE_DIR`): serve an already generated report directory.

## Focused WebKit pass

Run the small sticky positioning, keyboard focus/shortcut, and disclosure checks on
WebKit (pixel comparisons stay on Linux Chromium only):

```bash
npm run test:webkit
```

## Container pixel comparisons

Pixel baselines are pinned to the exact Linux Chromium image digest used in CI
(see `scripts/container.mjs`). Requires Docker:

```bash
npm run test:container
```

Update reviewed reference screenshots deliberately (explain each baseline change in the
PR):

```bash
npm run test:container:update
```

Only reviewed reference screenshots are committed under `*-snapshots/`. On failure,
expected, actual, diff, and trace artifacts are written under `test-results/`.

## Scenario catalog

`scenarios/*.md` describe, one file per area, the behaviour the Playwright tests cover and
the gaps that remain. Each file is a `# Title`, optional prose, then one block per
scenario:

```markdown
### `coverage-sort-siblings` · Sort siblings and keep folders first for File

- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)
- Given: the linked fixture report with nested folders
- When: the File and Lines headings are pressed
- Then: File keeps folders first and Lines mixes folders with files
```

`Spec`, `Given` and `Then` are required and `When` is optional; indent continuation lines
by two spaces. IDs are unique lower-case words joined by hyphens. A scenario without
`Status` is active and needs a test. The other statuses are `gap` (coverage is missing),
`off` or `off (reason)` (taken out of the suite) and `swift-owned` (covered by Swift unit
tests).

Tag every `test(...)` with exactly one scenario. The themes and widths one `test(...)` is
looped over share its tag.

```ts
test("sorts siblings", { tag: "@flow:coverage-sort-siblings" }, async ({ page }) => {
```

Check the catalog against the tests of both configs, without a server or a browser:

```bash
npm run coverage:matrix
```

It prints covered and active counts per area and the gaps, and fails on an active scenario
without a test, a gap with one, a test without exactly one known `@flow:` tag, a duplicate
ID, an unknown status or a malformed block. `npm run coverage:matrix -- --markdown
summary.md` also appends the report as Markdown; the path is relative to this folder.

## CI commands

The `Browser (Chromium)` job in `.github/workflows/ci.yml` generates the deterministic
fixture site with `node Tests/ReportBrowser/scripts/run.mjs --generate-only
build/browser-site`, then inside the pinned container runs:

```bash
npm ci --no-audit --no-fund
npx tsc --noEmit
node --test scripts/*.test.mjs
npm run coverage:matrix
node scripts/run.mjs --site /site --timing /results/timing.json --timing-group browser
REPORT_WEBKIT=1 PLAYWRIGHT_JUNIT_OUTPUT_NAME=/results/webkit-junit.xml \
  node scripts/run.mjs --site /site --project=webkit
```
