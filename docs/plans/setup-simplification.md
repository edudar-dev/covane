# Plan: set up Covane without a script

Status: approved; commit 1 is done. Priority P2.

## Context

A SwiftPM repository that adopts Covane needs its own copy of what
`scripts/test-report.sh` does: find the build folder and `default.profdata`, list every
test bundle, call `xcrun llvm-cov export` with an ignore pattern, collect the JUnit
files into `--junit` arguments, and read the commit subject from git. The README shows
the same shell under "Usage", and its CI example leaves it as a comment.

None of it is specific to a repository:

- `swift test --enable-code-coverage` already writes an `llvm-cov export` of every test
  bundle, at the path `swift test --show-codecov-path` prints.
- Checked on this package with Swift 6.4.2: that file is format 3.0.1. Cut down to the
  files under `Sources`, it gives the same pages and `totals.json` (date aside) as the
  script's own export. Uncut, it also lists test files and generated files under the
  build folder, which Covane refuses today.

## Target

```yaml
- uses: edudar/covane/setup@v0.4.0
- name: Tests
  run: swift test --enable-code-coverage --xunit-output build/results/tests.xml
- name: Report
  run: |
    covane --output build/site --junit unit=build/results --title "Kit" \
      --pages-branch gh-pages --summary "$GITHUB_STEP_SUMMARY"
```

The publish step stays as it is, apart from `--junit unit=build/results`. Locally the
same two commands work, with no script.

## Decisions to review

1. **Files outside `--sources` are left out** of the report instead of stopping the
   command. If no file is inside, it still fails, naming the folder. This also replaces
   `-ignore-filename-regex`. The cost: a `--sources` that is too narrow now gives a
   smaller report rather than an error. A note on stderr gives the number left out.
2. **`--export` is optional.** Without it the command asks
   `swift test --show-codecov-path` in the current folder, and fails with a message
   saying to run the tests with `--enable-code-coverage` if the file isn't there.
   `--sources` defaults to `Sources`. Xcode, clang and Rust projects, and builds with
   their own `--scratch-path`, pass `--export` as today.
3. **`--junit` also takes a folder** (`[label=]folder`): every `.xml` file in it, by
   name. SwiftPM writes only the files for the frameworks that have tests (here only
   `tests-swift-testing.xml`), so naming both, as the README does, can fail.
   - For a report, a missing or empty folder is an error.
   - For `publish` and `unavailable` it is a note on stderr, since the tests may have
     stopped before writing anything.
4. **The commit and subject come from git by default**, as `publish` already does.
   `--commit` and `--subject` override them. Outside a git checkout both are left out.
5. **`scripts/test-report.sh` is deleted.** Covane's CI calls the binary it built, so it
   exercises the same path an adopter uses.

Not planned:

- A command that runs the tests: flags differ between repositories, and CI needs the
  test step's own outcome for `publish`.
- A report Action wrapping these calls: after the changes above it would hide two
  commands behind as many lines of YAML.
- Defaults for `--output`, `--title` or `--pages-branch`: each is one short flag, and
  guessing them would change where files go or what is fetched.

## Commits

Each is test-first, leaves CI working and stops for approval.

1. Leave out files outside the sources folder; D2 and D3, README.
2. `--export` and `--sources` optional; README.
3. `--junit` folders for all three commands; D10, README.
4. Commit and subject from git for reports; D5, D7, README.
5. CI calls `covane` directly and the script goes; D9, README "Usage", "Use in CI" and
   "Building".

## Verifying

- Unit tests for the filtering, the option defaults and which files a folder yields.
- After commit 2: a report from this package with no `--export`, compared with the
  script's output, and looked at over localhost.
- A scratch package with two test targets, XCTest and Swift Testing, to confirm that
  SwiftPM's export covers both and which XML files appear.
- Failing tests: whether SwiftPM still writes the export, and that an export left by an
  earlier run is never reported as the current one. If it can be, decision 2 needs an
  age check against `default.profdata` before commit 2.
- CI on both images after commit 5, including the export's format version there.

## Afterwards

Release 0.4.0 (only when told), so the target above works as written. The website plan
shows the same steps.
