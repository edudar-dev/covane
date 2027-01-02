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

## Runtime coverage

See which parts of the report's scripts and stylesheets ran in the Chromium checks:

```bash
npm run coverage:web
```

After the tests, it prints a share for every file in `Sources/CovaneCore/Web/Scripts/` and
`Styles/`, counting non-whitespace characters, and for scripts the lines holding any that
did not run. Stylesheet comments count neither way, and `@media` lines and their closing
braces are not rules Chromium reports as used. It reports only; no percentage fails the
run. A focused run (`-- --grep ...`) reports what that run reached. `REPORT_WEB_DIR` points
at another `Web` folder. CI prints it in the Chromium checks' log and adds the shares,
without the uncovered lines, to the job summary. `npm run coverage:web --
--coverage-markdown summary.md` appends that Markdown to a file; the path is relative to
this folder.

Every Chromium spec takes `test` from `./web-coverage.js`, which records over CDP and is
Playwright's own `test` without `REPORT_WEB_COVERAGE=1`. A page made by a context the test
creates is recorded too.

Chromium forgets a page's coverage when the page is left, so the fixture reads it first: at
`goto`, `reload`, and `close`, when a script or a link leaves the page, and at the end. A
page with JavaScript disabled cannot be held at a link, so what it used is lost if the test
leaves it that way. `goBack`, `goForward`, and popups (such as `target=_blank`) are not
handled.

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

### From scenario to test

1. Describe the behaviour in the area's file, linking to the part of `docs/spec/` that owns
   it. To record a missing test for later, add `- Status: gap` and stop here.
2. Write its test in a `*.spec.ts` file, taking `Given`, `When` and `Then` as the setup,
   action and assertions. To close a gap, do the same and remove its `Status` line.
3. Run that test with `npm test -- --grep @flow:<id>` (`npm run test:webkit` or
   `npm run test:smoke` for a WebKit or smoke test), then `npm run coverage:matrix`.

Change the scenario and its test together when behaviour changes, and remove both when the
behaviour goes. A scenario is the reviewable statement of what its test checks.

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
summary.md` also appends the report as Markdown; the path is relative to this folder. CI
adds it to the job summary, with the gaps folded away.

## CI commands

The `Browser (Chromium)` job in `.github/workflows/ci.yml` generates the deterministic
fixture site with `node Tests/ReportBrowser/scripts/run.mjs --generate-only
build/browser-site`, then inside the pinned container runs:

```bash
npm ci --no-audit --no-fund
npx tsc --noEmit
node --test scripts/*.test.mjs
npm run coverage:matrix -- --markdown /summary.md
REPORT_WEB_COVERAGE=1 REPORT_WEB_DIR=/web \
  node scripts/run.mjs --site /site --coverage-markdown /summary.md \
  --timing /results/timing.json --timing-group browser
REPORT_WEBKIT=1 PLAYWRIGHT_JUNIT_OUTPUT_NAME=/results/webkit-junit.xml \
  node scripts/run.mjs --site /site --project=webkit
```

`/summary.md` is the step's `$GITHUB_STEP_SUMMARY`, mounted into the container.
`playwright.config.ts` wires `scripts/scenario-annotations-reporter.mjs` so Chromium and
WebKit JUnit XML carry `covane.*` scenario `<properties>` (title, `Given`/`When`/`Then`,
and commit-pinned `Scenario`/`Spec` links when `GITHUB_REPOSITORY` and `GITHUB_SHA` are
set; CI forwards both into the container).
