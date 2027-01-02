import assert from "node:assert/strict";
import test from "node:test";
import { parseCatalog } from "./scenario-catalog.mjs";

const SPEC = "- Spec: [Coverage page](../../../docs/spec/report-ui.md#coverage-page)";
const FIELDS = [SPEC, "- Given: a report", "- Then: a figure shows"];
const HEADING = "### `coverage-figure` · Shows the figure";

function parse(...lines) {
  return parseCatalog([{ name: "coverage.md", text: ["# Coverage", "", ...lines].join("\n") }]);
}

function assertProblem(result, pattern) {
  assert.equal(result.errors.length, 1, result.errors.join("\n"));
  assert.match(result.errors[0], pattern);
}

test("reads a scenario without Status as active", () => {
  const { scenarios, errors } = parse("Prose about the area.", "", HEADING, "", ...FIELDS);
  assert.deepEqual(errors, []);
  assert.deepEqual(scenarios, [
    {
      id: "coverage-figure",
      title: "Shows the figure",
      area: "coverage",
      status: "active",
      location: "coverage.md:5",
      line: 5,
      spec: "[Coverage page](../../../docs/spec/report-ui.md#coverage-page)",
      given: "a report",
      when: null,
      then: "a figure shows",
    },
  ]);
});

for (const [written, status] of [
  ["gap", "gap"],
  ["off", "off"],
  ["off (flaky on CI)", "off"],
  ["swift-owned", "swift-owned"],
]) {
  test(`reads Status: ${written}`, () => {
    const { scenarios, errors } = parse(HEADING, `- Status: ${written}`, ...FIELDS);
    assert.deepEqual(errors, []);
    assert.equal(scenarios[0].status, status);
  });
}

test("accepts a When field and indented continuation lines", () => {
  const result = parse(HEADING, ...FIELDS, "  and stays put", "- When: it is clicked");
  assert.deepEqual(result.errors, []);
  assert.equal(result.scenarios[0].when, "it is clicked");
  assert.equal(result.scenarios[0].then, "a figure shows and stays put");
});

for (const written of ["skipped", "gaps", "gap (reason)", "swift-owned-ish", "off reason"]) {
  test(`reports the unknown status ${written}`, () => {
    const result = parse(HEADING, `- Status: ${written}`, ...FIELDS);
    assertProblem(result, /^coverage\.md:3: unknown status/);
  });
}

test("reports a duplicate ID across files", () => {
  const text = ["# Area", HEADING, ...FIELDS].join("\n");
  const result = parseCatalog([
    { name: "coverage.md", text },
    { name: "source.md", text },
  ]);
  assertProblem(result, /^source\.md:2: duplicate scenario ID `coverage-figure`.*coverage\.md:2/);
  assert.equal(result.scenarios.length, 1);
});

for (const [fault, lines, pattern] of [
  ["a heading without an ID", ["### Shows the figure"], /malformed scenario heading/],
  ["a heading with an uppercase ID", ["### `Figure` · Shows the figure"], /malformed scenario heading/],
  ["a scenario below the wrong heading level", ["## `figure` · Shows the figure"], /unexpected line/],
  ["a list item before the first scenario", ["- Status: gap"], /unexpected line/],
]) {
  test(`reports ${fault}`, () => {
    assertProblem(parse(...lines), pattern);
  });
}

for (const [fault, lines, pattern] of [
  ["a missing Spec", FIELDS.slice(1), /has no Spec field/],
  ["a missing Given", [SPEC, "- Then: a figure shows"], /has no Given field/],
  ["a missing Then", FIELDS.slice(0, 2), /has no Then field/],
  ["a repeated field", [...FIELDS, "- Then: again"], /repeated field Then/],
  ["an unknown field", [...FIELDS, "- And: more"], /unknown field And/],
  ["an empty field", [...FIELDS, "- When:"], /unexpected line/],
  ["loose prose in a block", [...FIELDS, "Loose prose."], /unexpected line/],
  ["a heading inside the list", [...FIELDS, "## Sorting"], /unexpected line/],
  ["a Spec outside docs/spec", ["- Spec: README.md", ...FIELDS.slice(1)], /Spec must link/],
]) {
  test(`reports ${fault}`, () => {
    assertProblem(parse(HEADING, ...lines), pattern);
  });
}
