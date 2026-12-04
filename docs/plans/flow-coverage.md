# Plan: behavioral flow coverage for smoke tests

Status: exploratory 2026-12-03; deferred until prototyped in a real repository. Priority
P3.

## Context

Line and region coverage (D2) measure which source lines executed during tests. For unit
tests that assert local behavior, this is a strong signal. For smoke tests (launching a
macOS app or CLI end-to-end), line coverage is misleading: startup and UI wiring execute
thousands of lines without asserting their behavior, inflating coverage with false
coverage.

`docs/plans/project-structures.md` keeps coverage unit-test-only and quantifies smoke
tests through JUnit scenario counts, duration, baseline deltas, and History status. This
document explores the next step: **behavioral flow coverage**, intersecting a declared
graph of user-visible actions and state transitions with the graph of smoke test cases
that actively verify them.

## Concept

Instead of measuring executed lines, flow coverage measures two things:

- **Action (node) coverage:** which user-visible entry points (menu items, keyboard
  shortcuts, toolbar/context actions, CLI subcommands and flags) exist in the product and
  are verified by at least one passing smoke test.
- **Transition (edge) coverage:** which multi-step user flows `(State, Action) ->
  NextState` (for example `FolderOpen --[rename]--> FileRenamed` or
  `EditorDirty --[save]--> EditorClean`) are verified.

The intersection of the **declared flow graph** and the **verified smoke test graph**
produces four sets:

1. **Verified (green):** edge exists in the product and is asserted by at least one
   passing smoke test, linked directly to those test cases.
2. **Broken (red):** edge exists in the product and a smoke test covering it failed.
3. **Gap (untested):** edge exists in the product and zero smoke tests verify it.
4. **Stale / orphan (warning):** a smoke test references a flow ID that no longer exists
   in the product, catching drift.

## Where the declared graph comes from

The hardest part of behavioral coverage is keeping the denominator accurate so it does not
rot like a manual checklist:

1. **Live command / entry-point registry (most feasible):** the product emits its own
   registered actions at test time — for a macOS app, `NSApp.mainMenu` items, SwiftUI
   `Commands`, or a central `UserAction` enum; for a CLI, its subcommands and flags.
   Adding a new command automatically adds an uncovered node until a smoke test verifies
   it.
2. **Explicit state-transition specification (best signal):** a lightweight finite-state
   model in code (similar to model-based testing) defining valid `(State, Action) ->
   NextState` transitions, which can also drive or validate the smoke runner.
3. **Runtime UI/accessibility discovery (complementary):** introspecting the menu bar and
   `accessibilityIdentifier` tree of a running macOS app to catch unregistered controls in
   the current window state.
4. **Pure static extraction from arbitrary source (not recommended):** SwiftUI view
   bodies, closures, async tasks, and AppKit responder chains blur user intent and
   internal plumbing, making static call-graph extraction brittle.

## Avoiding false flow coverage

A naive runtime trace ("was action X invoked?") still allows weak tests that trigger an
action without checking its result. An edge should count as covered only when a **passing
smoke scenario explicitly asserts it** — for example via a harness
(`smoke.verify(.editorSave) { ... assert(...) }`) that emits verified flow IDs only on
passing assertions (as JUnit `<properties>` on each `<testcase>` or a companion JSON
trace).

## Potential Covane integration

If the prototype proves useful, Covane can support flow coverage without changing unit
line/region coverage (D2) or `totals.json` format version 1 (D5):

- **Decoupled input:** a small, language-agnostic JSON file (`--flows <flows.json>`)
  holding declared nodes/edges (and optional test-case links, or JUnit `<properties>`
  referencing flow IDs). Works identically for macOS apps, CLIs, and web apps.
- **Static UI:** a Flows section on `tests.html` (or a dedicated `Flows` tab) showing
  verified/total counts, baseline delta, an inline SVG graph with no external JS
  libraries, and a filterable gap list linking covered edges to their smoke test cases.
- **History:** optional flow coverage totals in `totals.json` (version 1) and trend
  tracking across commits.

## Prototype first (before adding to Covane)

To avoid speculative abstraction, validate the schema in a real repository (such as
`twin-panes`) first:

1. Assign stable IDs to user-facing commands/actions (or dump `NSMenu` / command IDs) and
   a small set of key state transitions.
2. Have `--smoke-test` run named scenarios, assert postconditions, and emit both JUnit XML
   (one `<testcase>` per scenario) and a JSON mapping `scenario -> [verified flow IDs]`.
3. Print `verified / total` and the uncovered flow list in CI.
4. Once the format and signal prove valuable in practice, design the exact Covane CLI
   flag, schema, and UI in a follow-up plan.
