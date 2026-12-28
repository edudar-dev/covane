import assert from "node:assert/strict";
import test from "node:test";
import { checkCoverage, listTests, testsInReport } from "./coverage-matrix.mjs";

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
