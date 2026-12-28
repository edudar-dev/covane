// Checks the Markdown scenario catalog against the Playwright tests and reports its gaps.

import { spawnSync } from "node:child_process";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseCatalog } from "./scenario-catalog.mjs";

const scriptPath = fileURLToPath(import.meta.url);
const browserDir = path.resolve(path.dirname(scriptPath), "..");
const scenariosDir = path.join(browserDir, "scenarios");
const FLOW_PREFIX = "flow:";
const PLAYWRIGHT_CONFIGS = ["playwright.config.ts", "playwright.smoke.config.ts"];
const LIST_TIMEOUT_MS = 60_000;
const LIST_MAX_BYTES = 64 * 1024 * 1024;
// The configs refuse to load without a server URL; listing never requests it.
const UNUSED_BASE_URL = "http://127.0.0.1:9";

function readCatalogFiles() {
  return fs
    .readdirSync(scenariosDir)
    .filter((name) => name.endsWith(".md"))
    .sort()
    .map((name) => ({ name, text: fs.readFileSync(path.join(scenariosDir, name), "utf8") }));
}

/**
 * The tests in a `playwright test --list --reporter=json` report.
 *
 * @returns {ListedTest[]}
 *
 * @typedef {object} ListedTest
 * @property {string} location `file:line`
 * @property {string} title
 * @property {string[]} flows the IDs of its `@flow:` tags
 */
export function testsInReport(report) {
  const specsIn = (suite) => [...suite.specs, ...(suite.suites ?? []).flatMap(specsIn)];
  return report.suites.flatMap(specsIn).map(({ file, line, title, tags }) => ({
    location: `${file}:${line}`,
    title,
    flows: tags.filter((tag) => tag.startsWith(FLOW_PREFIX)).map((tag) => tag.slice(FLOW_PREFIX.length)),
  }));
}

/** Lists the tests of the main config, WebKit included, and of the smoke config. */
export function listTests() {
  return PLAYWRIGHT_CONFIGS.flatMap((config) => testsInReport(listReport(config)));
}

function listReport(config) {
  const cli = createRequire(import.meta.url).resolve("@playwright/test/cli");
  const env = { ...process.env, REPORT_BASE_URL: UNUSED_BASE_URL, REPORT_WEBKIT: "1" };
  // Any of these would send the report to a file instead of stdout.
  delete env.PLAYWRIGHT_JSON_OUTPUT_DIR;
  delete env.PLAYWRIGHT_JSON_OUTPUT_FILE;
  delete env.PLAYWRIGHT_JSON_OUTPUT_NAME;
  const run = spawnSync(process.execPath, [cli, "test", "--list", "--reporter=json", `--config=${config}`], {
    cwd: browserDir,
    env,
    encoding: "utf8",
    maxBuffer: LIST_MAX_BYTES,
    timeout: LIST_TIMEOUT_MS,
  });
  if (run.error) throw run.error;
  if (run.status !== 0) {
    throw new Error(`playwright test --list failed for ${config}:\n${listFailure(run)}`);
  }
  return JSON.parse(run.stdout);
}

// Load errors are in the report; without a report, the output says what went wrong.
function listFailure({ stdout, stderr }) {
  if (!stdout.startsWith("{")) return `${stderr}${stdout}`;
  return JSON.parse(stdout).errors.map(({ message }) => message).join("\n");
}

/** Every way the tests and the catalog's scenarios disagree. */
export function checkCoverage(scenarios, tests) {
  const known = new Set(scenarios.map(({ id }) => id));
  const tested = new Set(tests.flatMap(({ flows }) => flows));
  const errors = [];
  for (const { location, title, flows } of tests) {
    const name = `${location} "${title}"`;
    if (flows.length !== 1) errors.push(`${name}: needs exactly one @flow: tag, has ${flows.length}`);
    for (const id of flows.filter((id) => !known.has(id))) errors.push(`${name}: unknown scenario \`${id}\``);
  }
  for (const { id, status, location } of scenarios) {
    if (status === "active" && !tested.has(id)) {
      errors.push(`${location}: \`${id}\` has no test tagged @flow:${id}`);
    }
    if (status === "gap" && tested.has(id)) {
      errors.push(`${location}: \`${id}\` is a gap but has a test; remove its Status line`);
    }
  }
  return errors;
}

function main() {
  const { scenarios, errors: catalogErrors } = parseCatalog(readCatalogFiles());
  const errors = [...catalogErrors, ...checkCoverage(scenarios, listTests())];
  for (const scenario of scenarios.filter(({ status }) => status === "gap")) {
    console.log(`gap: ${scenario.id} · ${scenario.title}`);
  }
  for (const error of errors) console.error(error);
  if (errors.length > 0) process.exitCode = 1;
}

if (process.argv[1] === scriptPath) main();
