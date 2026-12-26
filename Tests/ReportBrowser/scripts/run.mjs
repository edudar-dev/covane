import { spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { generateReportSite, startStaticServer } from "./site.mjs";

const TEST_TIMEOUT_MS = 120_000;
const browserDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const repoRoot = path.resolve(browserDir, "../..");

function parseArgs(argv) {
  let generateOnly = null;
  let siteDir = process.env.REPORT_SITE_DIR || null;
  const playwrightArgs = [];
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--generate-only") {
      generateOnly = argv[i + 1];
      if (!generateOnly) throw new Error("--generate-only requires an output directory.");
      i += 1;
    } else if (arg === "--site") {
      siteDir = argv[i + 1];
      if (!siteDir) throw new Error("--site requires a directory.");
      i += 1;
    } else {
      playwrightArgs.push(arg);
    }
  }
  return { generateOnly, siteDir, playwrightArgs };
}

function runPlaywright(args, env) {
  return new Promise((resolve, reject) => {
    const bin = path.join(browserDir, "node_modules", ".bin", "playwright");
    const child = spawn(bin, ["test", ...args], {
      cwd: browserDir,
      stdio: "inherit",
      env,
    });
    const timer = setTimeout(() => {
      console.error(`Playwright run timed out after ${TEST_TIMEOUT_MS}ms.`);
      child.kill("SIGTERM");
    }, TEST_TIMEOUT_MS);
    const forwardSignal = (signal) => child.kill(signal);
    process.on("SIGINT", forwardSignal);
    process.on("SIGTERM", forwardSignal);
    child.once("error", (err) => {
      clearTimeout(timer);
      process.off("SIGINT", forwardSignal);
      process.off("SIGTERM", forwardSignal);
      reject(err);
    });
    child.once("exit", (code, signal) => {
      clearTimeout(timer);
      process.off("SIGINT", forwardSignal);
      process.off("SIGTERM", forwardSignal);
      resolve(signal ? 1 : (code ?? 1));
    });
  });
}

async function main() {
  const { generateOnly, siteDir: providedSiteDir, playwrightArgs } = parseArgs(process.argv.slice(2));
  if (generateOnly) {
    await generateReportSite(path.resolve(generateOnly), { repoRoot });
    return;
  }

  let tempSiteDir = null;
  let server = null;
  try {
    const siteDir = providedSiteDir
      ? path.resolve(providedSiteDir)
      : (tempSiteDir = fs.mkdtempSync(path.join(os.tmpdir(), "covane-rb-site-")));
    if (!providedSiteDir) {
      await generateReportSite(siteDir, { repoRoot });
    }
    server = await startStaticServer(siteDir);
    const exitCode = await runPlaywright(playwrightArgs, {
      ...process.env,
      REPORT_BASE_URL: server.url,
    });
    process.exitCode = exitCode;
  } finally {
    if (server) await server.close();
    if (tempSiteDir) fs.rmSync(tempSiteDir, { recursive: true, force: true });
  }
}

main().catch((err) => {
  console.error(err instanceof Error ? err.message : String(err));
  process.exitCode = 1;
});
