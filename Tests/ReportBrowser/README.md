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
run. A focused run (`-- --grep ...`) reports what that run reached. CI prints it in the
Chromium checks' log. `REPORT_WEB_DIR` points at another `Web` folder.

Every Chromium spec takes `test` from `./web-coverage.js`, which records over CDP and is
Playwright's own `test` without `REPORT_WEB_COVERAGE=1`. A page made by a context the test
creates is recorded too.

Chromium forgets a page's coverage when the page is left, so the fixture reads it first: at
`goto` and `reload`, when a script or a link leaves the page, and at the end. A page with
JavaScript disabled cannot be held at a link, so what it used is lost if the test leaves it
that way. `goBack` and `goForward` are not handled.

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

## CI commands

The `Browser (Chromium)` job in `.github/workflows/ci.yml` generates the deterministic
fixture site with `node Tests/ReportBrowser/scripts/run.mjs --generate-only
build/browser-site`, then inside the pinned container runs:

```bash
npm ci --no-audit --no-fund
npx tsc --noEmit
node --test scripts/sanitize-junit.test.mjs scripts/site.test.mjs scripts/container.test.mjs \
  scripts/web-coverage.test.mjs scripts/web-coverage-recording.test.mjs
REPORT_WEB_COVERAGE=1 REPORT_WEB_DIR=/web \
  node scripts/run.mjs --site /site --timing /results/timing.json --timing-group browser
REPORT_WEBKIT=1 PLAYWRIGHT_JUNIT_OUTPUT_NAME=/results/webkit-junit.xml \
  node scripts/run.mjs --site /site --project=webkit
```
