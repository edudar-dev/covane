import fs from "node:fs";
import path from "node:path";
import { parseCatalog } from "./scenario-catalog.mjs";

const FLOW_PREFIX = "flow:";
const REPO_PATTERN = /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+$/;
const COMMIT_PATTERN = /^[0-9a-f]{7,40}$/i;
const SPEC_TARGET_PATTERN = /\(\.\.\/\.\.\/\.\.\/(docs\/spec\/[a-z-]+\.md(?:#[a-z0-9-]+)?)\)$/;

export function readScenarioMap(scenariosDir) {
  const files = fs
    .readdirSync(scenariosDir)
    .filter((name) => name.endsWith(".md"))
    .sort()
    .map((name) => ({ name, text: fs.readFileSync(path.join(scenariosDir, name), "utf8") }));
  const { scenarios } = parseCatalog(files);
  return new Map(scenarios.map((scenario) => [scenario.id, scenario]));
}

export function scenarioIdFromTags(tags) {
  for (const raw of tags ?? []) {
    const tag = raw.replace(/^@/, "");
    if (tag.startsWith(FLOW_PREFIX)) {
      const id = tag.slice(FLOW_PREFIX.length);
      if (id) return id;
    }
  }
  return null;
}

export function specRelativePath(specField) {
  return SPEC_TARGET_PATTERN.exec(specField ?? "")?.[1] ?? null;
}

export function annotationsForScenario(scenario, { repository, commit } = {}) {
  if (!scenario) return [];
  const annotations = [{ type: "covane.title", description: scenario.title }];
  if (scenario.given) annotations.push({ type: "covane.detail.Given", description: scenario.given });
  if (scenario.when) annotations.push({ type: "covane.detail.When", description: scenario.when });
  if (scenario.then) annotations.push({ type: "covane.detail.Then", description: scenario.then });
  if (REPO_PATTERN.test(repository ?? "") && COMMIT_PATTERN.test(commit ?? "")) {
    const base = `https://github.com/${repository}/blob/${commit}`;
    annotations.push({
      type: "covane.link.Scenario",
      description: `${base}/Tests/ReportBrowser/scenarios/${scenario.area}.md#L${scenario.line}`,
    });
    const specPath = specRelativePath(scenario.spec);
    if (specPath) {
      annotations.push({ type: "covane.link.Spec", description: `${base}/${specPath}` });
    }
  }
  return annotations;
}
