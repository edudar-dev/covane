import assert from "node:assert/strict";
import test from "node:test";
import {
  annotationsForScenario,
  scenarioIdFromTags,
  specRelativePath,
} from "./scenario-annotations.mjs";

const SCENARIO = {
  id: "tests-case-details",
  title: "Inline case details disclose cleanly",
  area: "tests",
  status: "active",
  location: "tests.md:120",
  line: 120,
  spec: "[Test metadata](../../../docs/spec/tests-and-history.md#test-metadata-covane-junit-properties)",
  given: "rows with metadata",
  when: "disclosures are toggled",
  then: "they expand inline",
};

test("extracts flow ID with or without leading @", () => {
  assert.equal(scenarioIdFromTags(["@flow:tests-case-details"]), "tests-case-details");
  assert.equal(scenarioIdFromTags(["flow:tests-filters"]), "tests-filters");
  assert.equal(scenarioIdFromTags(["@slow"]), null);
});

test("extracts repo-relative spec path and anchor", () => {
  assert.equal(
    specRelativePath(SCENARIO.spec),
    "docs/spec/tests-and-history.md#test-metadata-covane-junit-properties",
  );
  assert.equal(specRelativePath("[Other](README.md)"), null);
});

test("emits title, ordered detail entries, and commit-pinned GitHub links when repo and sha are valid", () => {
  const annotations = annotationsForScenario(SCENARIO, {
    repository: "edudar-dev/covane",
    commit: "abcdef0123456789abcdef0123456789abcdef01",
  });
  assert.deepEqual(annotations, [
    { type: "covane.title", description: "Inline case details disclose cleanly" },
    { type: "covane.detail.Given", description: "rows with metadata" },
    { type: "covane.detail.When", description: "disclosures are toggled" },
    { type: "covane.detail.Then", description: "they expand inline" },
    {
      type: "covane.link.Scenario",
      description:
        "https://github.com/edudar-dev/covane/blob/abcdef0123456789abcdef0123456789abcdef01/Tests/ReportBrowser/scenarios/tests.md#L120",
    },
    {
      type: "covane.link.Spec",
      description:
        "https://github.com/edudar-dev/covane/blob/abcdef0123456789abcdef0123456789abcdef01/docs/spec/tests-and-history.md#test-metadata-covane-junit-properties",
    },
  ]);
});

test("omits GitHub links when repository or commit SHA is missing or invalid", () => {
  const withoutEnv = annotationsForScenario({ ...SCENARIO, when: null });
  assert.deepEqual(withoutEnv, [
    { type: "covane.title", description: "Inline case details disclose cleanly" },
    { type: "covane.detail.Given", description: "rows with metadata" },
    { type: "covane.detail.Then", description: "they expand inline" },
  ]);

  const withBranch = annotationsForScenario(SCENARIO, {
    repository: "edudar-dev/covane",
    commit: "main",
  });
  assert.equal(withBranch.some((a) => a.type.startsWith("covane.link.")), false);
});
