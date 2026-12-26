# Report Browser Tests

Development-only TypeScript Playwright Test suite for generated Covane reports.
`swift test` stays independent of Node.

## Setup

```bash
cd Tests/ReportBrowser
npm ci
npx playwright install chromium
```

## Run locally

Build `covane`, generate the fixture site with fixed date/revision/locale/timezone,
serve it read-only on a free loopback port, and run all browser checks:

```bash
npm test
```

Run a focused test or headed debugging:

```bash
npm test -- --grep "1360x900"
npm run test:headed -- --grep "short viewport"
```

Run against an existing generated directory (for example a disposable CSS-edit copy):

```bash
REPORT_SITE_DIR=/path/to/site npm test
```

## Container pixel comparisons

Pixel baselines are pinned to the exact Linux Chromium image digest used in CI
(see `scripts/container.mjs`). Requires Docker:

```bash
npm run test:container
```

Update reviewed reference screenshots deliberately:

```bash
npm run test:container:update
```

Only reviewed reference screenshots are committed under `*-snapshots/`. On failure,
expected, actual, diff, and trace artifacts are written under `test-results/`.
