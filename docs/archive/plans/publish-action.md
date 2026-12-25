# Plan: publishing as part of the Covane binary

Status: draft, waiting for review. Steps 1 to 3 are committed. Step 4 (Covane's own CI
calls `report` and `publish`; the four scripts deleted; D9 and README rewritten) is done
in the working tree, not committed. Step 6 (the `setup` Action, `setup/`) is done in the working tree, not committed, and
unverified as an Action until a tag exists. Left: step 5 (the maintainer verifies on the
real repository), then 7 and 8.

Follows [report-history.md](report-history.md). Priority: **P2**, because every repository
that wants the per-commit history would otherwise copy four shell scripts and about
100 lines of workflow, as Twin Panes' draft integration did.

## Context

- Step 8 of the history plan put the publishing logic in Covane's own repository as
  shell scripts (`pages-runs.sh`, `pages-baseline.sh`, `prepare-site.sh`,
  `publish-site.sh`) and workflow YAML (D9). They are committed locally, not pushed.
- Twin Panes' draft copies those scripts and adapts the workflow. Each further
  repository would repeat that.
- The shell has no unit tests; the same logic in Swift does.
- Aim, from the maintainer: a repository integrates by calling the binary with its own
  parameters, in as few CI steps as possible.

## Decisions to review

1. **The binary does it all; no scripts to copy.** A repository's CI needs its own steps
   to run the tests and write the `llvm-cov export` (its objects differ), then:
   - `covane report --export ... --sources ... --output build/site --title "Twin Panes"
     [--junit ...] --pages-branch gh-pages`: as today, plus the baseline.
   - `covane publish --site build/site --title "Twin Panes" --pages-branch gh-pages
     --tests-outcome ${{ steps.tests.outcome }} --report-outcome ${{ steps.report.outcome }}`
     on pushes to `main`.
   Everything else is decided inside Covane and unit-tested.
2. **`--pages-branch <name>` on `report`.** The newest run on that branch that has
   coverage becomes the baseline, read with `git` from the repository's own remote
   (the checkout's credentials already work for it). Nothing is compared when the branch
   or a usable run is missing. `--baseline <totals.json>` stays for other uses.
3. **`covane publish`** (D1: the command does the I/O, `CovaneCore` decides). It takes the
   commit and subject from the repository (`git`), overridable by `--commit` and
   `--subject`. It:
   - fetches the branch into a temporary worktree (an orphan branch is created when it
     doesn't exist yet, so no manual setup beyond the Pages setting);
   - puts the site in `tests/<7-char sha>/`, replacing a folder already there. When the
     outcomes say the tests or the report failed, it writes the unavailable page (D8)
     with the reason instead of the site: "The package tests failed", "did not run", or
     "The coverage report could not be built";
   - removes the oldest runs past `--runs-to-keep` (default 100) by each `totals.json`
     `date`, rebuilds the history (D7) and the root redirect to `tests/`, adds
     `.nojekyll`;
   - commits as the Actions bot and pushes, retrying once after a rejected push by
     rebuilding from the remote;
   - exits non-zero when it can't publish, so the run is visibly red.
   Outcome values are GitHub Actions' (`success`, `failure`, `skipped`), documented.
4. **Installing the binary.** One step per job fetches the pinned release and checks its
   `.sha256`. Either a tiny `setup` Action in this repository
   (`uses: edudar/covane/setup@v0.4.0`, installing that same release) or a pinned-version
   script; see the open questions. Covane's own CI builds the binary instead (D9).
5. **Runner.** Covane is a macOS binary, so both the report and the publishing need a
   macOS runner. No Linux build exists (DESIGN.md backlog).
6. **Retire the shell.** The four scripts and the inline steps go; D9 is rewritten
   around the commands.
7. **Twin Panes** then keeps only its test run and export, plus the install, `report`
   and `publish` steps; `covane.lock` and `covane.sh` go if the install step replaces
   them. Its draft integration is not committed.

## Commit sequence

Each commit leaves Covane's CI working, and ends verified and stopped for approval.

1. Run selection and pruning in `CovaneCore` (which runs exist, which to drop, which is
   the baseline, what reason a failed run gets), with unit tests.
2. `--pages-branch` on `report`: the baseline from the branch. Runnable on a scratch
   repository.
3. `covane publish`: the worktree, the folder, the history, the commit and the push.
   Runnable on a scratch bare repository. May split into the files and the git part.
4. Covane's own CI calls `report` and `publish` (with the binary it built); delete the
   four scripts; D9 and README rewritten.
5. **Verify on Covane's own repository first** (maintainer: switch the Pages source to
   `gh-pages`; then push): one run publishes, a second shows the change column, a
   deliberately failing test publishes the unavailable page and keeps the earlier run.
6. The `setup` Action or script, per the answer below.
7. Release 0.4.0 (only when told).
8. Twin Panes switches to the commands at 0.4.0.

## Verifying

- Unit tests for run selection, pruning, baseline choice and the failure reasons; the
  commands run against a scratch bare repository, the result served over localhost and
  looked at (list, run folder, unavailable page, root redirect), in both themes and at
  phone width.
- Real Actions behaviour (checkout credentials, the push, Pages serving the branch) can
  only be seen at step 5.

## Open questions

- Install step: a `setup` Action (one `uses:` line, versioned by tag) or a script each
  repository vendors (what Twin Panes' `covane.sh` is today)? The Action is shorter for
  adopters.
- Write access: run `publish` in the test job (fewest steps, but the job's token can then
  push while it runs the pull request's code; fork pull requests are read-only anyway),
  or in a separate job that gets `contents: write` and the site as an artifact (two more
  steps per repository, safer)? Planned: separate job.
- Should `publish` also run `report` when given an export, so a repository calls one
  command? Not planned: the two have different failure handling.
