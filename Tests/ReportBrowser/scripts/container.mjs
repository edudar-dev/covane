import { spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { generateReportSite } from "./site.mjs";

// Single source of truth for the pinned Linux Chromium environment (matches ci.yml).
export const CONTAINER_IMAGE =
  "mcr.microsoft.com/playwright:v1.66.1-noble@sha256:6e51ecafc37cbc4a35e851b5610767561f89e7f0de7d2e91032b74a24f854199";

const INTERRUPT_SIGNALS = ["SIGINT", "SIGTERM"];
const browserDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const repoRoot = path.resolve(browserDir, "../..");

async function main() {
  const args = process.argv.slice(2);
  if (args[0] === "--print-image") {
    console.log(CONTAINER_IMAGE);
    return;
  }

  const tempSiteDir = fs.mkdtempSync(path.join(os.tmpdir(), "covane-rb-site-"));
  // Handling the signals keeps Node alive, so the finally block still removes the site.
  let docker = null;
  let isInterrupted = false;
  const stopContainer = () => {
    isInterrupted = true;
    // Always SIGTERM: the container's shell carries on after a proxied SIGINT.
    docker?.kill("SIGTERM");
  };
  for (const signal of INTERRUPT_SIGNALS) process.on(signal, stopContainer);
  try {
    await generateReportSite(tempSiteDir, { repoRoot });
    if (isInterrupted) {
      process.exitCode = 1;
      return;
    }
    const innerCommand = [
      "npm ci --no-audit --no-fund",
      `node scripts/run.mjs --site /site ${args.map((a) => `'${a.replaceAll("'", "'\\''")}'`).join(" ")}`,
    ].join(" && ");

    const exitCode = await new Promise((resolve, reject) => {
      docker = spawn(
        "docker",
        [
          // Without --init the shell is PID 1, which ignores SIGTERM.
          "run", "--rm", "--init", "--ipc=host", "--platform", "linux/amd64",
          "-v", `${tempSiteDir}:/site:ro`,
          "-v", `${browserDir}:/work`,
          "-v", "covane-rb-node-modules:/work/node_modules",
          "-w", "/work",
          "-e", "REPORT_SNAPSHOTS=1",
          "-e", "PLAYWRIGHT_SKIP_BROWSER_DOWNLOAD=1",
          "-e", "TZ=UTC",
          "-e", "LC_ALL=C.UTF-8",
          CONTAINER_IMAGE,
          "sh", "-c", innerCommand,
        ],
        { stdio: "inherit" },
      );
      docker.once("error", reject);
      docker.once("exit", (code) => resolve(code ?? 1));
    });
    process.exitCode = exitCode;
  } finally {
    for (const signal of INTERRUPT_SIGNALS) process.off(signal, stopContainer);
    fs.rmSync(tempSiteDir, { recursive: true, force: true });
  }
}

main().catch((err) => {
  console.error(err instanceof Error ? err.message : String(err));
  process.exitCode = 1;
});
