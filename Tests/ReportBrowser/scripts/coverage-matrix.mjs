// Checks the Markdown scenario catalog and reports its gaps.

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseCatalog } from "./scenario-catalog.mjs";

const scriptPath = fileURLToPath(import.meta.url);
const scenariosDir = path.resolve(path.dirname(scriptPath), "../scenarios");

function readCatalogFiles() {
  return fs
    .readdirSync(scenariosDir)
    .filter((name) => name.endsWith(".md"))
    .sort()
    .map((name) => ({ name, text: fs.readFileSync(path.join(scenariosDir, name), "utf8") }));
}

function main() {
  const { scenarios, errors } = parseCatalog(readCatalogFiles());
  for (const scenario of scenarios.filter(({ status }) => status === "gap")) {
    console.log(`gap: ${scenario.id} · ${scenario.title}`);
  }
  for (const error of errors) console.error(error);
  if (errors.length > 0) process.exitCode = 1;
}

if (process.argv[1] === scriptPath) main();
