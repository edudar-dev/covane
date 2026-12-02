# Plan: report tabs, per-commit history, deltas and branch coverage

Status: steps 2 to 6 done; step 8 implemented (D9), waiting for review.

Covers Covane and the two repositories that publish its report (Covane itself and
Twin Panes). Priorities: **P1** broken today, **P2** asked-for features, **P3** depends
on data that may not exist.

## Context

- https://edudar.github.io/twin-panes/ returns 404. The last two Twin Panes CI runs on
  `main` failed, the first of them on the commit that moved the tests page into Covane
  0.2.0 (`5d2e764`). Not diagnosed yet; the report step failing and the deploy getting
  an empty or partial site is the first suspect.
- Both repositories deploy with `actions/deploy-pages`, which replaces the whole site on
  every run. Keeping earlier commits' reports needs storage that survives a deploy.
- Covane writes one run's site; it knows nothing about earlier runs.
- DESIGN.md D4 leaves out a branch column because llvm-cov exports no branch data for
  Swift. Clang (C, C++) and Rust do export `branches`, and clang with
  `-fcoverage-mcdc` exports MC/DC (`mcdc_records`), which is condition coverage.

## Decisions to review

1. **Layout (item 2).** Every page's header shows the project name (`--title`, for
   example `Twin Panes`), and under it two tabs: **Coverage** (`index.html`) and
   **Tests** (`tests.html`). Tabs are plain links, so they work with scripts off; the
   current page's tab is marked. Source pages show the tabs with Coverage selected,
   plus their path. The Tests tab appears only when the site has a tests page. This
   changes the output's look and `--title`'s meaning (the project, not "coverage").
2. **History storage (items 3, 4).** Publish from a `gh-pages` branch instead of
   `deploy-pages`: CI checks the branch out, adds `tests/<commit>/` and commits it. The
   Pages source of both repositories moves from "GitHub Actions" to that branch (a
   settings change). Rejected: rebuilding from workflow artifacts, which expire.
   `<commit>` is the 7-character short hash, as the headline shows it.
3. **Latest and earlier commits (item 4).** `tests/index.html` redirects to the newest
   commit's folder (a `<meta http-equiv="refresh">`, so no script) and lists every
   published commit with its date, subject and line coverage, so earlier ones stay
   reachable. Each report links back to that list. The site root redirects to `tests/`.
   Covane writes the list page from the `totals.json` files of the published runs
   (decision 5), so it looks like the rest of the site; the CI script only moves files.
4. **Retention.** Keep the newest 100 commits; older folders are removed when a new one
   is published, so the branch doesn't grow without bound.
5. **Deltas (item 5).** Each run also writes `totals.json`: commit, date, test counts,
   and covered/total lines per module and file. A new `--baseline <totals.json>` option
   reads the previous run's file and adds a change column to the coverage table (per
   module and file, in percentage points, for example `+0.4`), the headline and the
   Markdown summary. Files new since the baseline show `new`. The baseline is the
   newest published commit on `main`, so pull requests compare against `main` too.
6. **Branch and condition coverage (item 6).** Read `branches` and `mcdc_records` from
   the export and add **Branches** and **Conditions** columns (covered of total, with
   percentage), each shown only when the export has such data. For Swift projects,
   Twin Panes and Covane included, these columns will not appear unless a check of a
   real export shows the data is there. D4 changes accordingly.
7. **Runs without data (added after the Twin Panes 404).** A push whose tests fail has no
   coverage, and CI must still publish that commit's folder instead of skipping it or
   replacing the site with an empty one. `covane unavailable` writes a page and a
   `totals.json` for such a run that say what is missing and why (the reason is given by
   CI, for example "Package tests failed"). The history lists the commit with the reason
   in place of coverage. Earlier runs stay published, so the site as a whole never goes
   empty. Runs without data are never used as a baseline: CI takes the newest published
   run that has coverage.

## Commit sequence

Each step ends verified and stops for approval, per AGENTS.md.

1. **P1 — Twin Panes: fix the 404.** Read the failing runs' logs, find why the site
   isn't served, fix it in Twin Panes (or in Covane, if the release is at fault, as a
   bug fix with its own test and a patch release). Done when the Pages URL serves the
   current report.
2. **P2 — Covane: tabs.** The header and tabs on index, source and tests pages;
   README and D3/D4 updated. Runnable: any site built afterwards shows the tabs.
3. **P2 — Covane: `totals.json`.** Written beside `index.html` on every run; format
   described in DESIGN.md.
4. **P2 — Covane: `--baseline`.** Change column in the table, headline and summary.
   May split into the table and the summary if over 250 lines.
5. **P2 — Covane: history page.** A `covane history --runs <folder> --output <file>`
   mode that writes `tests/index.html` (redirect plus list) from the runs' `totals.json`
   files. Command-line shape to confirm in review.
6. **P3 — Covane: branch and condition columns.** First check a real Swift export and a
   clang export for `branches` and `mcdc_records`; test with a clang fixture.
7. **Release Covane 0.3.0** (only when told). Covane's own CI no longer waits for it:
   it runs the code under test (D9). Twin Panes needs it.
8. **Covane CI: publish history** (D9). Publish from the `gh-pages` branch, publish
   `tests/<commit>/`, fetch the baseline, run the history mode, prune past 100. The
   maintainer switches the Pages source to the branch.
9. **Twin Panes CI: the same**, with its lock bumped to 0.3.0.

## Checklist

Covane code steps only, run in order. Steps 1 and 7 to 9 involve another repository, a
release or the Pages settings, so they are done by hand when the maintainer says so. Each
item stops for approval before its commit (AGENTS.md "Commits").

- [x] Step 2: tabs (header, Coverage and Tests tabs, README and D3/D4 updated)
- [x] Step 3: `totals.json` written beside `index.html`, format in DESIGN.md
- [x] Step 4a: `--baseline` option and the table's change column (D6)
- [x] Step 4b: `--baseline` change in the headline and the Markdown summary
- [x] Step 5a: `--subject` option, recorded in `totals.json` (D5)
- [x] Step 5b: `covane history` mode writing `tests/index.html` (D7)
- [x] Step 6a: read `branches` and `mcdc_records`, add them up per file and module, record
  them in `totals.json` (D5)
- [x] Step 6b: Branches and Conditions columns in the index, shown only when the export
  has the data (D4); a real Swift export has none, clang with `-fcoverage-mcdc` has both
- [x] Step 6c-1: `unavailable` in `totals.json`; `--baseline` refuses such a run (D5, D6)
- [x] Step 6c-2: `covane unavailable` command and page (decision 7; D8)
- [x] Step 6c-3: the history lists them with the reason (D7)
- [ ] Step 7: release 0.3.0 (maintainer; needed by Twin Panes only)
- [x] Step 8a: scripts that choose, publish and prune the site and find the baseline;
  `test-report.sh` takes the baseline and subject; the pinned-release launcher removed
  (D9)
- [x] Step 8b: workflow builds Covane from the checkout and publishes from a `publish`
  job to `gh-pages`; `deploy-pages` removed (D9)
- [ ] Step 8c: maintainer creates the `gh-pages` branch and switches the Pages source
- [ ] Step 9: Twin Panes CI (superseded: [publish-action.md](publish-action.md) packages
  the publishing as a command and Actions first)

## Verifying

- Unit tests for every new page part and option, as usual.
- Steps 2 to 6: run the built `covane` on this package's own export and JUnit output,
  with a baseline from an earlier run, and look at the pages in light, dark and phone
  width.
- Steps 8 and 9: after the push, open `tests/` (redirects to the newest commit), an
  earlier commit's folder, and the site root, and check the job summary's deltas.

## Open questions

- (Settled) Keep 100 commits; only `main` publishes; a failed push still publishes its
  folder through `covane unavailable` (D9).
- Branch and condition columns when the export has none: hide them (planned) or show
  "no data"?
- (Settled: only main.) Should pull request runs publish too (under `tests/pr-<n>/`), or only `main`
  (planned)?
