# Working on Covane

Instructions for every coding agent and contributor in this repository, collected from
the maintainer's feedback. Follow them without being asked again. This file is the
single source: Claude Code reads it through `CLAUDE.md`; other agents read `AGENTS.md`
directly. Don't copy these rules into other files; point to this one. The process and
code design rules are copied from Twin Panes, where Covane started; the two
repositories can't share one file, so changes to the rules are made here on their own.

## Documentation map and reading order

Give each fact one authoritative home and link to it instead of paraphrasing elsewhere:

| Document | Owns |
|---|---|
| [README.md](README.md) | User-facing overview, installation, CLI options, and CI setup |
| `AGENTS.md` | Agent and contributor process, code design, review, and verification rules |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Compact decision ledger (`D1`–`D17`, settled and superseded choices) |
| [docs/spec/](docs/spec/README.md) | Current behavioural contracts (architecture, coverage, UI, tests/history, publishing/CI) |
| [docs/DISTRIBUTION.md](docs/DISTRIBUTION.md) | Releases, `cli-pack` channels, and the Cloudflare Worker website |
| [docs/archive/](docs/archive/README.md) | Frozen historical plans and legacy `D1`–`D12` lookup (read-only) |
| [GitHub issues](https://github.com/edudar-dev/covane/issues) | Open plans, multi-part work, review fix lists, and backlog items |

Before changing behaviour, read the relevant [docs/spec/](docs/spec/README.md) file (or
[docs/DISTRIBUTION.md](docs/DISTRIBUTION.md) for releases/website) and any decision IDs
it cites in [docs/DECISIONS.md](docs/DECISIONS.md). Use [README.md](README.md) for the
user-facing contract and [docs/archive/](docs/archive/README.md) only for historical
context.

When instructions conflict, the maintainer's instruction in the current task wins, then
this file, then [docs/DECISIONS.md](docs/DECISIONS.md), [docs/spec/](docs/spec/README.md),
and [docs/DISTRIBUTION.md](docs/DISTRIBUTION.md), then the patterns in existing code.

## Task modes and scope

- **Modes:**
  - *Implement or fix:* follow the full workflow below (design, test-first, verify, stop
    for approval).
  - *Review:* read-only unless asked to edit. Check claims against the code and by
    running tests rather than speculating.
  - *Question or explain:* read-only; make no edits.
  - *Docs-only:* edit documentation only; skip builds and tests.
- **Scope control:** touch only what the task requires. Don't reformat untouched files or
  refactor nearby code; note pre-existing issues in your summary instead. Ask before
  adding dependencies beyond Foundation, changing the output format others may depend on
  (page layout, paths, the Markdown summary, command-line options), or changing
  behaviour not covered by [docs/spec/](docs/spec/README.md) or
  [docs/DECISIONS.md](docs/DECISIONS.md).
- **Ambiguity:** stop and ask when instructions conflict, scope is unclear, or a change
  alters user-visible behaviour not settled in [docs/spec/](docs/spec/README.md) or
  [docs/DECISIONS.md](docs/DECISIONS.md). For minor implementation choices within the
  spec, pick the plain option and state the assumption in your handoff.

## How to write code

1. **Interface first, then tests, then implementation.** Define the types and
   signatures with doc comments and minimal compiling stub bodies. Write fully
   functional tests that assert the intended behaviour, and watch those assertions fail
   because the implementation is missing. Never use `fatalError`, an unconditional
   failure, or a placeholder assertion to manufacture a failing test. Then implement
   until the tests pass. This is the order of work, not of commits: never commit a stub.
2. **Bugs: one commit each.** Each bug gets its own failing test → fix → verify, and its
   own commit. Order fixes so each commit is safe on its own (a fix that surfaces new
   errors lands after the fix that handles them). See "Commits" for when to stop for
   approval.
3. **Plan before big work.** For multi-part work, write a plan with severity or
   priority on a GitHub issue (using sub-issues when increments ship separately), get it
   reviewed, then implement.
   - Order the commits so each one leaves something the maintainer can run: an option
     or output that works end to end early, extended by later commits, rather than a
     feature that is reachable only in its final step.
   - Do not add new plan or review files to the repository. Record larger plans,
     review fix lists (with P0–P3 severities defined in "Code review" below), and
     deferred backlog items in [GitHub issues](https://github.com/edudar-dev/covane/issues).
   - Keep the issue updated while the work is in progress (status and changed steps).
     Once settled, move decisions into [docs/DECISIONS.md](docs/DECISIONS.md) and current
     behaviour into [docs/spec/](docs/spec/README.md) or
     [docs/DISTRIBUTION.md](docs/DISTRIBUTION.md). Historical plans under
     [docs/archive/plans/](docs/archive/README.md) are frozen; never edit them.
4. **Prove it on real input.** A feature isn't done because unit tests pass: run the
   built `covane` on a real `llvm-cov export` (this package's own coverage will do) and
   look at the pages it writes, in both themes and at phone width when the look
   changed.
   - Always view the pages through a local web server (for example
     `python3 -m http.server` in the site folder, then open `http://localhost:<port>/`),
     never as `file://` URLs: styles don't render correctly from `file://`, so what
     you see there proves nothing about the look.

## Code design

These rules apply to code you write or change. Existing code may not follow them:
don't copy its violations into new code, and don't refactor code outside your task to
fix them. Note what you saw in the summary instead (or in a GitHub issue if it's
worth scheduling). Where the rules conflict, the earlier one wins.

The rules govern the project's own code and logic. Where the language, a framework or
the standard library sets a convention, the convention wins: protocol conformances keep
their required signatures, and APIs modelled on the standard library may follow its
shape (`popFirst()` both changes state and returns a value).

1. **Correct and readable before clever.** Code is read far more than it's written.
   Prefer the plain version unless a measurement says otherwise.
2. **Names say what things mean.** Name variables, types and functions after what they
   are in the problem, not their type or role in the code (`missedLines`, not `list2`;
   no `Manager`, `Helper`, `Util`, `Data`, `Info`). A name that needs a comment to
   explain it is the wrong name. Booleans read as facts (`isCovered`).
3. **One responsibility per unit.** A type or module has one reason to change. If
   describing it takes "and", or its parts don't use each other's state, split it. A
   function does one thing at one level of abstraction: it either decides or does the
   detail, not both. Extract when a block needs a comment to say what it does, not to
   reach a line count.
4. **Dependencies point inward.** The `CovaneCore` library takes values and closures
   and does no file I/O; the `covane` command parses arguments and reads and writes
   files (D1 in [docs/spec/README.md](docs/spec/README.md#package-architecture)). Pass
   dependencies in; don't reach for globals or singletons
   from inside the logic. Where a test needs to stand in for the outer side, cross the
   boundary with a closure or a small protocol owned by the inner side.
5. **No speculative abstraction.** Add a protocol, generic, layer or extension point
   only when there's a second implementation or a test double that needs it now.
   Duplicate twice before extracting a shared helper (rule of three), and only merge
   code that changes for the same reason. This is about sharing code between call
   sites; extracting a block inside one unit to name it (rule 3) needs no second use.
6. **No hidden effects.** A function either answers a question or changes state, not
   both, and its name says which. Don't mutate arguments or shared state that the
   signature doesn't make obvious. Prefer values and immutability; keep mutable state
   in one owner.
7. **Errors are explicit.** Handle or propagate every error; never swallow one silently
   or turn it into a default value without saying why. Validate at the boundary, then
   trust the data inside. No force-unwraps or `fatalError` for conditions that can
   happen at runtime.
8. **Small, honest interfaces.** Keep things as private as possible. Few parameters
   (group related ones into a type past about three); no Boolean flag that switches a
   function between two behaviours: write two functions.
9. **Tests are code too.** Each test checks one behaviour, has a name that states it,
   and is fast, independent and repeatable. A unit test asserts one specific operation
   (or a closely related chain) and its result. Split scenarios that exercise
   independent operations so a failure identifies the broken behaviour immediately.
   Test through public behaviour, not private details (see also "Verifying" below).
10. **Every comment has a reason to exist.** A comment that restates what the code
    already says is noise: it costs reading time and goes stale when the code changes.
    Delete it, or improve the names until it isn't needed.
    - Keep a comment only when it says something the code can't: why it's done this
      way, a constraint or invariant, a trade-off or rejected alternative, a workaround
      and what it works around, or a reference (a decision ID in `docs/DECISIONS.md`, a
      bug, a spec).
    - Public declarations whose contract isn't obvious from the signature get a doc
      comment stating it: what it promises, what it expects, what it throws. `public`
      marks the boundary between `CovaneCore` and the command, not an API for outside
      users.
    - Test: if deleting the comment loses no information a reader couldn't get from
      the code in a few seconds, delete it.
    - No commented-out code, no changelogs or author notes in comments (that's what
      version control is for), no `TODO` without where it's tracked.
11. **Meaningful numbers have names.** Don't scatter magic numbers through source or
    test files. Express meaningful numeric values as constants with names describing
    what they represent (limits, sizes, thresholds, fixture dimensions). Keep constants
    close to the behaviour they govern; share them when they represent the same
    contract. Ordinary counting and indexing literals need no extra names.

Before handing back a change, check its diff against this list and fix what it breaks,
or say why you didn't.

**Performance:** measure before optimizing (rule 1) and record before/after numbers in
the plan or commit message.

## Code review

Judge changes against "Code design", [docs/DECISIONS.md](docs/DECISIONS.md), the
relevant [docs/spec/](docs/spec/README.md) or
[docs/DISTRIBUTION.md](docs/DISTRIBUTION.md) contracts, and test coverage.

- **Doc-sync gate:** whenever a change alters behaviour, decisions, CLI options, output
  layout, release/website setup, or architecture, verify that the owning document in
  the documentation map is updated in the same change and that links and decision IDs
  still match. Treat missing or contradictory updates to owning docs as actionable
  findings.

- **Severity scale** (also used in review fix-list issues):
  - **P0 (Critical):** wrong coverage numbers, data loss, crash, or security issue
    (such as a checkout path or other private detail leaking into the output). Blocks
    commit/merge.
  - **P1 (High):** broken behaviour, or missing error handling on a real path. Blocks
    commit/merge.
  - **P2 (Medium):** edge-case bug, missing test for non-trivial logic, or clear
    design-rule violation in new code. Fix before closing the work.
  - **P3 (Low):** clarity, naming, minor cleanup, or non-blocking polish.
- **Findings format:** cite `file:line`, severity, what fails (or which rule is
  broken), and a concrete fix. Verify suspected issues in the code or with a test
  instead of guessing. Separate pre-existing issues from issues introduced by the diff.

## Verifying

Before implementing, run the smallest relevant check that demonstrates the intended
failure, such as `swift test --filter <TestName>`. Don't run the full suite just to
establish this failing baseline. After implementing, run all of these before
committing; CI runs them too:

```bash
swift format lint --strict --recursive Package.swift Plugins Sources Tests
```

```bash
swift test
```

```bash
swift build --scratch-path .build/x86_64-check --build-system native --triple x86_64-apple-macosx12.0
```

For documentation changes (links, anchors, retired-doc references, frozen
`docs/archive/plans/`, decision statuses, and `docs/spec/` drift markers), run:

```bash
python3 scripts/check-docs.py
```

```bash
python3 -m unittest scripts/test-check-docs.py
```

(`--build-system native` is a temporary stopgap while SwiftPM builds plugin tools for
the target triple. The separate `--scratch-path` keeps `.build/debug` pointing at a
binary that runs on this machine.)

For report UI, CSS, or script changes, also run the Playwright suite (and smoke pass
when relevant) documented in
[Tests/ReportBrowser/README.md](Tests/ReportBrowser/README.md). Verify presentation and
interaction in Playwright rather than asserting HTML, CSS, or script text in Swift; keep
Swift assertions for coverage math, escaping, fidelity, privacy, data formats, and
palette tokens.

Reuse successful results when the reviewed change is unchanged: approval to commit
does not itself require another run. Rerun only when code, tests, build settings or
the environment have changed since verification. A change that touches only
documentation needs no builds or tests and does not invalidate earlier results.

- CI tests on `xcode-27` (macOS 27) with the image's default Swift (the deployment target
  remains macOS 12, D1), and on `ubuntu-latest`, `ubuntu-24.04-arm`, and `windows-latest`
  with Swift 6.4: don't use APIs or language features that either toolchain or macOS 12
  lacks.
- CI lints with the newest image's swift-format. If your local version disagrees with
  CI, CI is right.
- The x86_64 build matters because releases ship a universal binary.
- Changes to `scripts/release/package-release.sh` or the release workflow: also run the script
  and check the bundle it writes (`unzip`, `lipo -archs`, run the binary).
- Tests leave nothing behind: temp folders are removed, nothing is written outside
  them.
- Don't keep tests that can't fail (constants checked against themselves).
- **Test framework:** Swift Testing (`import Testing`, `@Test`, `#expect`).
- **No flaky timing tests:** avoid wall-clock sleeps and fixed wall-time thresholds.
- **Honest reporting:** never claim a check passed unless you ran it after your final
  edit and saw it pass. If a check could not run or was skipped, state which and why.

## Commits

- **Commit only when the maintainer says "commit"; push only when they say "push"**
  ("commit and push" means both). "Push when the check passes" means wait for CI green.
- **By default, stop after each logical change.** Implement and verify one commit's
  worth of work, then wait for approval before committing or starting the next. Never
  pile several fixes or steps into one dirty working tree.
- **Batches only when told.** The maintainer may say to commit and carry on, usually
  for a list of bug fixes. Then commit each fix on its own once it's verified and move
  to the next without pausing. Stop and ask if a fix turns out bigger or different than
  planned.
- Each commit is **one logical change**, builds, and passes every check. Aim for **at
  most 250 changed lines**, counting tests and docs but not generated files; going over
  is fine only to keep one logical change together, and **350 is the hard limit**.
  Split larger work into a sequence of commits.
- Never commit failing or disabled tests.
- **Commit messages:** short imperative subject, plain text without emoji, then a body
  saying what changed and why.
- **Git safety:** work on `main` unless asked to use a branch. Never force-push,
  rewrite or amend pushed history, or run destructive commands (`git reset --hard`,
  `git checkout -- .`, `git clean -fd`) without explicit approval. Stage only the files
  belonging to your change (`git add <paths>`); never use `git add -A` or
  `git commit -a`, so unrelated or parallel work in the tree is left untouched.
- **Releases:** tagging a release publishes it; tag only when the maintainer says so.
  `--generate-notes` in `release.yml` lists merged pull request titles and a compare link,
  and misses commits pushed straight to `main`; after the release workflow creates a GitHub
  Release, update its notes (`gh release edit <tag> --notes ...`) with a concise,
  human-readable summary of the changes since the previous tag.
- **Handoff summary:** when handing back a change or stopping for approval, briefly
  report: (1) what changed and why, (2) verification results (exact checks run or
  skipped and why), (3) assumptions made or deviations from these rules, and
  (4) pre-existing issues noticed outside scope.

## Documentation

- **When to update docs:**
  - Follow the documentation map at the top of this file: update
    [docs/DECISIONS.md](docs/DECISIONS.md), the owning file under
    [docs/spec/](docs/spec/README.md), or [docs/DISTRIBUTION.md](docs/DISTRIBUTION.md)
    in the same piece of work whenever code changes a decision, contract, or release /
    website setup.
  - [README.md](README.md): for user-facing changes (options, output, installing).
  - Do not edit files under [docs/archive/](docs/archive/README.md); they are frozen.
- **When to create docs:** don't add new plan or review files under `docs/`. Track new
  plans, review fix lists, and backlog items in
  [GitHub issues](https://github.com/edudar-dev/covane/issues). Don't create side
  documents for decisions; fold them into [docs/DECISIONS.md](docs/DECISIONS.md) and
  the owning spec.
- **Public repository hygiene:** never include personal file names, checkout paths or
  other private details in docs, fixtures or commits.
- **Style:** keep prose concise and plain (no emoji), wrap Markdown lines at ~90–95
  characters, and cite decisions by ID from [docs/DECISIONS.md](docs/DECISIONS.md) (for
  example `D3`).
