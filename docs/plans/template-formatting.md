# Mustache template formatting

Status: approved. Steps 1–2 committed. Step 3 verified, pending commit.
Step 4 pending.

## Context and behavior

Issue #22 asks for readable template sources and focused diffs. The 17 templates
currently occupy 66 lines, with entire tables and SVG charts on single lines.
D1 and D3 define the renderer and embedded assets. Formatting must preserve visible
text, attributes, section behavior, and whitespace inside source code and failure output.

Use two-space indentation for HTML, SVG, and Mustache sections. Keep inline text and
its surrounding elements together where inserting a newline would change spacing.
Wrap long opening tags between attributes. Preserve raw source insertion inside
`<code>`, failure text inside `<pre>`, and script insertion exactly.

## Commit sequence

Each step is P3 maintenance and must stay within the repository's 350-line limit.

1. Format layout, redirect, unavailable, source, and their header/minimap partials.
2. Format the coverage index and its card, node, attribute, and cell partials.
3. Format the history page and SVG chart templates.
4. Format the tests page and suite partial.

Each commit leaves the generated report usable. Split a step further if its diff
would exceed the line limit.

## Verification

Before each step, run the smallest existing renderer/page test relevant to its files.
This formatting change has no missing behavior to demonstrate with a failing test.
Use existing assertions to detect accidental changes, adding a regression test only
if a concrete whitespace-sensitive case lacks coverage.

After each step, run the required lint, full Swift tests, and x86_64 build. Generate
reports from the package's real coverage export and inspect them through a local web
server. Compare visible text, links, code indentation, and failure output with the
baseline. Inspect light and dark themes at desktop and phone widths. Record any
blocked checks in the pull request.

## Step 1 verification status

- Renderer baseline passed (16 tests).
- Affected site and region checks passed (230 core tests and 6 CLI tests).
- Strict Swift lint and diff whitespace checks passed.
- x86_64 build passed with writable temporary module caches and `--disable-sandbox`.
- Full tests with coverage reached a CLI integration failure because its nested
  `swift package describe` was denied by `sandbox-exec`. Initial page whitespace
  failures were corrected and the affected checks rerun successfully.
- Resumed verification: full coverage tests and Intel build passed with isolated
  temporary scratch paths and `--disable-sandbox`; strict lint passed.
- Generated a real coverage report and inspected its desktop dark layout. Full
  theme/viewport comparison will follow the remaining steps.
- Earlier sandbox staging failure is retried with the workflow-authorized permissions.

## Step 2 verification status

- The maintainer approved making structural HTML assertions whitespace tolerant.
  Index tests ignore layout indentation; source, failure-output and renderer tests
  retain their exact whitespace assertions.
- The full suite passed after the assertion updates; strict lint and Intel build
  are checked before committing.

## Step 3 verification status

- The 67 focused history and chart baseline tests passed.
- Full tests, strict lint and the Intel build passed after formatting. Three
  structural history assertions needed the approved layout whitespace tolerance.
