import assert from "node:assert/strict";
import test from "node:test";
import {
  checkCoverage,
  listTests,
  markdownReport,
  summarizeCoverage,
  testsInReport,
  textReport,
} from "./coverage-matrix.mjs";

function scenario(status) {
  return { id: "sort", title: "Sorts", area: "coverage", status, location: "coverage.md:3" };
}

function listed(...flows) {
  return { location: "coverage.spec.ts:7", title: "sorts rows", flows };
}

function assertProblems(scenarios, tests, ...patterns) {
  const errors = checkCoverage(scenarios, tests);
  assert.equal(errors.length, patterns.length, errors.join("\n"));
  patterns.forEach((pattern, index) => assert.match(errors[index], pattern));
}

test("reads the flow tags of specs in nested suites", () => {
  const spec = { file: "a.spec.ts", line: 7, title: "sorts", tags: ["slow", "flow:sort"] };
  const report = { suites: [{ specs: [], suites: [{ specs: [spec] }] }] };
  assert.deepEqual(testsInReport(report), [{ location: "a.spec.ts:7", title: "sorts", flows: ["sort"] }]);
});

test("accepts an active scenario with a test, whatever its number of matrix cases", () => {
  assertProblems([scenario("active")], [listed("sort"), listed("sort")]);
});

for (const status of ["gap", "off", "swift-owned"]) {
  test(`accepts a ${status} scenario without a test`, () => {
    assertProblems([scenario(status)], []);
  });
}

test("reports an active scenario without a test", () => {
  assertProblems([scenario("active")], [], /^coverage\.md:3: `sort` has no test tagged @flow:sort/);
});

test("reports a gap scenario with a test", () => {
  assertProblems([scenario("gap")], [listed("sort")], /^coverage\.md:3: `sort` is a gap but has a test/);
});

test("reports a test without a flow tag", () => {
  assertProblems([], [listed()], /^coverage\.spec\.ts:7 "sorts rows": needs exactly one @flow: tag, has 0/);
});

test("reports a test with several flow tags", () => {
  assertProblems([scenario("active")], [listed("sort", "sort")], /needs exactly one @flow: tag, has 2/);
});

test("reports a test naming an unknown scenario", () => {
  assertProblems([], [listed("sort")], /^coverage\.spec\.ts:7 "sorts rows": unknown scenario `sort`/);
});

test("lists the smoke and WebKit tests without a server or a browser", () => {
  const files = new Set(listTests().map(({ location }) => location.split(":")[0]));
  for (const file of ["rail-layout.spec.ts", "smoke/real-report.spec.ts", "webkit-checks.spec.ts"]) {
    assert.ok(files.has(file), `${file} is not listed`);
  }
});

const SUMMARY = {
  areas: [{ area: "coverage", covered: 1, active: 2, off: 3, swiftOwned: 4 }],
  gaps: [{ id: "wrap", title: "Wraps" }],
};

test("counts covered, active, off and Swift-owned scenarios by area", () => {
  const scenarios = [
    { id: "sort", area: "coverage", status: "active" },
    { id: "filter", area: "coverage", status: "active" },
    { id: "wrap", area: "coverage", status: "gap" },
    { id: "print", area: "source", status: "off" },
    { id: "escape", area: "source", status: "swift-owned" },
  ];
  const { areas, gaps } = summarizeCoverage(scenarios, [listed("sort")]);
  assert.deepEqual(areas, [
    { area: "coverage", covered: 1, active: 2, off: 0, swiftOwned: 0 },
    { area: "source", covered: 0, active: 0, off: 1, swiftOwned: 1 },
  ]);
  assert.deepEqual(gaps, [scenarios[2]]);
});

test("prints a row per area and lists the gaps as text", () => {
  const report = textReport(SUMMARY);
  assert.match(report, /^coverage +1\/2 +3 +4$/m);
  assert.match(report, /^Gaps \(1\):\n  wrap · Wraps$/m);
});

test("writes a Markdown table and gap list", () => {
  const report = markdownReport(SUMMARY, []);
  assert.match(report, /^\| coverage \| 1 \/ 2 \| 3 \| 4 \|$/m);
  assert.match(report, /^- `wrap` · Wraps$/m);
  assert.doesNotMatch(report, /Problems/);
});

test("folds the gap list away in the Markdown report", () => {
  assert.match(markdownReport(SUMMARY, []), /<details>\n<summary>Gaps \(1\)<\/summary>\n\n- `wrap` · Wraps\n\n<\/details>/);
});

test("ends the folded gap list with a blank line, so that appended Markdown renders", () => {
  assert.match(markdownReport(SUMMARY, []), /<\/details>\n\n$/);
});

test("lists problems in the Markdown report", () => {
  assert.match(markdownReport(SUMMARY, ["coverage.md:3: broken"]), /### Problems\n\n- coverage\.md:3: broken$/m);
});
