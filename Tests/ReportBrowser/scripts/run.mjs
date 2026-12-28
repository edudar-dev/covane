import { spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { sanitizeJUnitFile } from "./sanitize-junit.mjs";
import { generateReportSite, startStaticServer } from "./site.mjs";
import {
  formatWebCoverage,
  loadWebSources,
  markdownWebCoverage,
  measureWebCoverage,
  readCoverageRecords,
} from "./web-coverage-report.mjs";

const TEST_TIMEOUT_MS = 120_000;
const NANOSECONDS_PER_SECOND = 1_000_000_000;
const DEFAULT_TIMING_GROUP = "browser";
const browserDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const repoRoot = path.resolve(browserDir, "../..");

function parseArgs(argv) {
  let generateOnly = null;
  let siteDir = process.env.REPORT_SITE_DIR || null;
  let timingPath = process.env.PLAYWRIGHT_TIMING_OUTPUT_NAME || null;
  let timingGroup = DEFAULT_TIMING_GROUP;
  let coverageMarkdownPath = null;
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
    } else if (arg === "--timing") {
      timingPath = argv[i + 1];
      if (!timingPath) throw new Error("--timing requires an output JSON path.");
      i += 1;
    } else if (arg === "--timing-group") {
      timingGroup = argv[i + 1];
      if (!timingGroup) throw new Error("--timing-group requires a non-empty label.");
      i += 1;
    } else if (arg === "--coverage-markdown") {
      coverageMarkdownPath = argv[i + 1];
      if (!coverageMarkdownPath) throw new Error("--coverage-markdown requires a file path.");
      i += 1;
    } else {
      playwrightArgs.push(arg);
    }
  }
  return { generateOnly, siteDir, timingPath, timingGroup, coverageMarkdownPath, playwrightArgs };
}

function prepareTimingFile(timingPath) {
  fs.mkdirSync(path.dirname(timingPath), { recursive: true });
  fs.writeFileSync(timingPath, "{}\n", "utf8");
}

function writeTimingFile(timingPath, elapsedSeconds, groupLabel) {
  const payload = {
    elapsedSeconds,
    groups: [{ elapsedSeconds, label: groupLabel }],
  };
  fs.writeFileSync(timingPath, `${JSON.stringify(payload, null, 2)}\n`, "utf8");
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
  const {
    generateOnly,
    siteDir: providedSiteDir,
    timingPath: rawTimingPath,
    timingGroup,
    coverageMarkdownPath,
    playwrightArgs,
  } = parseArgs(process.argv.slice(2));
  if (generateOnly) {
    await generateReportSite(path.resolve(generateOnly), { repoRoot });
    return;
  }

  const timingPath = rawTimingPath ? path.resolve(rawTimingPath) : null;
  const rawJunitPath =
    process.env.PLAYWRIGHT_JUNIT_OUTPUT_NAME ||
    (process.env.CI ? "test-results/junit.xml" : null);
  const junitPath = rawJunitPath ? path.resolve(browserDir, rawJunitPath) : null;
  // Read before the run, so that a wrong folder fails at once.
  const webSources = process.env.REPORT_WEB_COVERAGE === "1"
    ? loadWebSources(path.resolve(process.env.REPORT_WEB_DIR || path.join(repoRoot, "Sources/CovaneCore/Web")))
    : null;
  if (coverageMarkdownPath && !webSources) {
    throw new Error("--coverage-markdown requires REPORT_WEB_COVERAGE=1.");
  }
  let tempSiteDir = null;
  let coverageDir = null;
  let server = null;
  try {
    const siteDir = providedSiteDir
      ? path.resolve(providedSiteDir)
      : (tempSiteDir = fs.mkdtempSync(path.join(os.tmpdir(), "covane-rb-site-")));
    if (!providedSiteDir) {
      await generateReportSite(siteDir, { repoRoot });
    }
    server = await startStaticServer(siteDir);
    if (timingPath) {
      prepareTimingFile(timingPath);
    }
    if (webSources) {
      coverageDir = fs.mkdtempSync(path.join(os.tmpdir(), "covane-rb-coverage-"));
    }
    const startNs = process.hrtime.bigint();
    let completed = false;
    let exitCode = 1;
    try {
      exitCode = await runPlaywright(playwrightArgs, {
        ...process.env,
        REPORT_BASE_URL: server.url,
        ...(coverageDir && { REPORT_WEB_COVERAGE_DIR: coverageDir }),
      });
      completed = true;
    } finally {
      if (timingPath && completed) {
        const elapsedSeconds = Number(process.hrtime.bigint() - startNs) / NANOSECONDS_PER_SECOND;
        writeTimingFile(timingPath, elapsedSeconds, timingGroup);
      }
      if (junitPath) {
        sanitizeJUnitFile(junitPath, { browserDir, repoRoot });
      }
    }
    if (webSources) {
      const records = readCoverageRecords(coverageDir);
      const coverage = measureWebCoverage(webSources, records);
      process.stdout.write(formatWebCoverage(coverage));
      // Appended, as $GITHUB_STEP_SUMMARY expects.
      if (coverageMarkdownPath) fs.appendFileSync(coverageMarkdownPath, markdownWebCoverage(coverage));
    }
    process.exitCode = exitCode;
  } finally {
    if (server) await server.close();
    if (coverageDir) fs.rmSync(coverageDir, { recursive: true, force: true });
    if (tempSiteDir) fs.rmSync(tempSiteDir, { recursive: true, force: true });
  }
}

main().catch((err) => {
  console.error(err instanceof Error ? err.message : String(err));
  process.exitCode = 1;
});
