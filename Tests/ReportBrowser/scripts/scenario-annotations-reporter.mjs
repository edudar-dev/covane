import path from "node:path";
import { fileURLToPath } from "node:url";
import { annotationsForScenario, readScenarioMap, scenarioIdFromTags } from "./scenario-annotations.mjs";

const browserDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const scenariosDir = path.join(browserDir, "scenarios");

/**
 * Adds `covane.*` scenario annotations to each Playwright test so the built-in JUnit
 * reporter emits them as `<testcase><properties>` entries.
 */
export default class ScenarioAnnotationsReporter {
  constructor() {
    this.scenarios = new Map();
    this.repository = process.env.GITHUB_REPOSITORY;
    this.commit = process.env.GITHUB_SHA;
  }

  printsToStdio() {
    return false;
  }

  onBegin() {
    this.scenarios = readScenarioMap(scenariosDir);
  }

  onTestEnd(test) {
    if (test.annotations.some((annotation) => annotation.type.startsWith("covane."))) {
      return;
    }
    const id = scenarioIdFromTags(test.tags);
    const annotations = annotationsForScenario(id ? this.scenarios.get(id) : null, {
      repository: this.repository,
      commit: this.commit,
    });
    test.annotations.push(...annotations);
  }
}
