# Working on Covane

Instructions for every coding agent and contributor in this repository. Claude Code
reads them through `CLAUDE.md`; other agents read `AGENTS.md` directly. The code design
and testing rules are copied from Twin Panes, where Covane started; the two
repositories can't share one file, so changes to the rules are made here on their own.

Background: [README.md](README.md) (what Covane does and how to run it).

## How to write code

1. **Interface first, then tests, then implementation.** Define types and signatures
   with doc comments and minimal compiling stubs, write tests that assert the intended
   behaviour and watch them fail, then implement until they pass. Never manufacture a
   failing test with `fatalError` or a placeholder assertion. Never commit a stub.
2. **Bugs: one commit each**, with its failing test, fix and verification.
3. **Plan before big work**, and get the plan reviewed before implementing.

## Code design

1. **Correct and readable before clever.**
2. **Names say what things mean**, not their type or role in the code. Booleans read
   as facts (`isCovered`).
3. **One responsibility per unit.** A function either decides or does the detail.
4. **Dependencies point inward.** The `CovaneCore` library takes values and
   closures and does no file I/O; the command reads and writes files.
5. **No speculative abstraction.** A protocol or generic needs a second
   implementation or a test double now. Duplicate twice before extracting a helper.
6. **No hidden effects.** A function answers a question or changes state, not both.
7. **Errors are explicit.** Handle or propagate every error; no force-unwraps or
   `fatalError` for conditions that can happen at runtime.
8. **Small, honest interfaces.** As private as possible; no Boolean flag that switches
   a function between two behaviours.
9. **Tests are code too.** One behaviour per test, a name that states it, fast,
   independent, repeatable. Test through public behaviour.
10. **Every comment has a reason to exist**: why, a constraint, a trade-off, a
    reference. Doc comments state contracts the signature doesn't. No commented-out
    code or `TODO` without where it's tracked.
11. **Meaningful numbers have names.**

Use Swift Testing (`import Testing`) for tests. No dependencies beyond Foundation
without asking first.

## Verifying

Run all of these before committing; CI runs them too:

```bash
swift format lint --strict --recursive Package.swift Sources Tests
```

```bash
swift test
```

```bash
swift build --triple x86_64-apple-macosx15.0
```

CI tests on macOS 15 and on the newest image, and lints with the newest image's
swift-format; if your local swift-format disagrees with CI, CI is right. Never claim a
check passed unless you ran it after your last edit.

Changes to `scripts/package-release.sh` or the release workflow: also run the script
and check the bundle it writes (`unzip`, `lipo -archs`, run the binary).

## Commits

- Commit only when the maintainer says "commit"; push only when they say "push".
- One logical change per commit, at most 250 changed lines (350 hard limit), building
  and passing every check. Never commit failing or disabled tests.
- Subject: short imperative, plain text, no emoji; then a body saying what and why.
- Work on `main`. Never force-push or rewrite pushed history. Stage only your files.
- Tagging a release publishes it: tag only when the maintainer says so.
