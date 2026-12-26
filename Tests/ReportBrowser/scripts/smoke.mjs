import { execFile, spawn } from "node:child_process";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { resolveCovaneBinary, startStaticServer } from "./site.mjs";

const execFileAsync = promisify(execFile);

const COVERAGE_TEST_TIMEOUT_MS = 180_000;
const GENERATE_TIMEOUT_MS = 60_000;
const SMOKE_RUN_TIMEOUT_MS = 120_000;
const browserDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const repoRoot = path.resolve(browserDir, "../..");

function parseArgs(argv) {
  let siteDir = process.env.REPORT_SITE_DIR || null;
  let exportPath = null;
  let skipTests = false;
  const junitInputs = [];
  const playwrightArgs = [];

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--site") {
      siteDir = argv[i + 1];
      if (!siteDir) throw new Error("--site requires a directory.");
      i += 1;
    } else if (arg === "--export") {
      exportPath = argv[i + 1];
      if (!exportPath) throw new Error("--export requires an llvm-cov JSON path.");
      i += 1;
    } else if (arg === "--junit") {
      const value = argv[i + 1];
      if (!value) throw new Error("--junit requires a [label=]file|folder argument.");
      junitInputs.push(value);
      i += 1;
    } else if (arg === "--skip-tests") {
      skipTests = true;
    } else {
      playwrightArgs.push(arg);
    }
  }
  return { siteDir, exportPath, skipTests, junitInputs, playwrightArgs };
}

function resolveJUnitInput(input) {
  const separator = input.indexOf("=");
  if (separator > 0) {
    const label = input.slice(0, separator);
    const target = input.slice(separator + 1);
    return `${label}=${path.resolve(target)}`;
  }
  return path.resolve(input);
}

function runCommand(command, args, { cwd, timeoutMs, env, label }) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, {
      cwd,
      stdio: "inherit",
      env,
    });
    const timer = setTimeout(() => {
      console.error(`${label} timed out after ${timeoutMs}ms.`);
      child.kill("SIGTERM");
    }, timeoutMs);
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

async function generateRealReportSite(siteDir, { exportPath, skipTests, junitInputs, tempRoot }) {
  const covaneBin = await resolveCovaneBinary(repoRoot);
  const args = ["--output", siteDir, "--title", "covane"];
  const resolvedJUnitInputs = junitInputs.map(resolveJUnitInput);

  if (exportPath) {
    args.push("--export", path.resolve(exportPath));
    for (const input of resolvedJUnitInputs) {
      args.push("--junit", input);
    }
  } else {
    let defaultJunitDir = null;
    if (!skipTests) {
      defaultJunitDir = path.join(tempRoot, "unit");
      fs.mkdirSync(defaultJunitDir, { recursive: true });
      const testExitCode = await runCommand(
        "swift",
        ["test", "--enable-code-coverage", "--xunit-output", path.join(defaultJunitDir, "tests.xml")],
        { cwd: repoRoot, timeoutMs: COVERAGE_TEST_TIMEOUT_MS, env: process.env, label: "swift test" },
      );
      if (testExitCode !== 0) {
        throw new Error(`swift test --enable-code-coverage exited with status ${testExitCode}.`);
      }
    }
    if (resolvedJUnitInputs.length > 0) {
      for (const input of resolvedJUnitInputs) {
        args.push("--junit", input);
      }
    } else if (defaultJunitDir && fs.readdirSync(defaultJunitDir).some((name) => name.endsWith(".xml"))) {
      args.push("--junit", `unit=${defaultJunitDir}`);
    }
  }

  await execFileAsync(covaneBin, args, {
    cwd: repoRoot,
    timeout: GENERATE_TIMEOUT_MS,
  });
}

function runPlaywrightSmoke(args, env) {
  const bin = path.join(browserDir, "node_modules", ".bin", "playwright");
  return runCommand(bin, ["test", "--config", "playwright.smoke.config.ts", ...args], {
    cwd: browserDir,
    timeoutMs: SMOKE_RUN_TIMEOUT_MS,
    env,
    label: "Playwright smoke run",
  });
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  let tempRoot = null;
  let server = null;
  try {
    let siteDir;
    if (options.siteDir) {
      siteDir = path.resolve(options.siteDir);
    } else {
      tempRoot = fs.mkdtempSync(path.join(os.tmpdir(), "covane-rb-smoke-"));
      siteDir = path.join(tempRoot, "site");
      fs.mkdirSync(siteDir, { recursive: true });
      await generateRealReportSite(siteDir, {
        exportPath: options.exportPath,
        skipTests: options.skipTests,
        junitInputs: options.junitInputs,
        tempRoot,
      });
    }
    server = await startStaticServer(siteDir);
    process.exitCode = await runPlaywrightSmoke(options.playwrightArgs, {
      ...process.env,
      REPORT_BASE_URL: server.url,
    });
  } finally {
    if (server) await server.close();
    if (tempRoot) fs.rmSync(tempRoot, { recursive: true, force: true });
  }
}

main().catch((err) => {
  console.error(err instanceof Error ? err.message : String(err));
  process.exitCode = 1;
});
