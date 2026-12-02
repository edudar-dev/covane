#!/usr/bin/env node
// Publishes a release to npm:
//
//   packaging/npm/publish.mjs --from-release v0.4.0 [--dry-run]
//
// npm uses your `npm login`, or trusted publishing in CI. COVANE_RELEASES_URL replaces
// the GitHub releases address (used by the tests).
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { parseArgs } from "node:util";

import { stage } from "./stage.mjs";

const USAGE = "usage: publish.mjs --from-release <tag, such as v0.4.0> [--dry-run]";
const USAGE_STATUS = 64;
const releaseAssets = fileURLToPath(new URL("../release_assets.py", import.meta.url));

class Failure extends Error {
  constructor(message, status = 1) {
    super(message);
    this.status = status;
  }
}

function options() {
  try {
    const { values } = parseArgs({
      options: { "from-release": { type: "string" }, "dry-run": { type: "boolean" } },
    });
    if (values["from-release"]) return values;
  } catch (error) {
    throw new Failure(`${error.message}\n${USAGE}`, USAGE_STATUS);
  }
  throw new Failure(USAGE, USAGE_STATUS);
}

// The download and checksum check are shared with the other publishers.
function download(tag, folder) {
  const base = process.env.COVANE_RELEASES_URL;
  const args = [releaseAssets, tag, folder, ...(base ? [`${base}/download`] : [])];
  const result = spawnSync("python3", args, { encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] });
  if (result.error) throw new Failure(`could not run python3: ${result.error.message}`);
  if (result.status !== 0) throw new Failure(`could not get release ${tag}`);
  return JSON.parse(result.stdout);
}

function publish(folder, isDryRun) {
  const args = ["publish", folder, "--access", "public", ...(isDryRun ? ["--dry-run"] : [])];
  const result = spawnSync("npm", args, { stdio: "inherit" });
  if (result.error) throw new Failure(`could not run npm: ${result.error.message}`);
  if (result.status !== 0) throw new Failure("npm publish failed");
}

function main() {
  const values = options();
  const work = fs.mkdtempSync(path.join(os.tmpdir(), "covane-publish."));
  try {
    const release = download(values["from-release"], path.join(work, "release"));
    stage(release, path.join(work, "package"));
    publish(path.join(work, "package"), values["dry-run"]);
  } finally {
    fs.rmSync(work, { recursive: true, force: true });
  }
}

try {
  main();
} catch (error) {
  if (!(error instanceof Failure)) throw error;
  console.error(`npm publish: ${error.message}`);
  process.exitCode = error.status;
}
