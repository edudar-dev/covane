#!/usr/bin/env node
// Runs the release's universal binary that the package carries.
const { spawnSync } = require("node:child_process");
const path = require("node:path");

const binary = path.join(__dirname, "..", "vendor", "covane");
const result = spawnSync(binary, process.argv.slice(2), { stdio: "inherit" });
if (result.error) {
  console.error(`covane: ${result.error.message}`);
  process.exit(1);
}
// A binary ended by a signal ends this process the same way, so callers see it.
if (result.signal) {
  process.kill(process.pid, result.signal);
} else {
  process.exit(result.status);
}
