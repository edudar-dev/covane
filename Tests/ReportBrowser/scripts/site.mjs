import { execFile } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

const FIXED_EPOCH = "1781524800"; // 2026-06-15T12:00:00Z
const FIXED_COMMIT = "a1b2c3d";
const FIXED_SUBJECT = "Pilot layout report";
const FIXED_TITLE = "Covane Pilot";
const ALPHA_FILE_COUNT = 36;
const LINES_PER_FILE = 6;
const COVERED_HIT_COUNT = 3;
const SHORTENED_HIT_COUNT = 12_345;
const LINE_END_COLUMN = 40;
const ALPHA_COVERED_COUNTS = [6, 5, 4];
const BUILD_TIMEOUT_MS = 180_000;
const GENERATE_TIMEOUT_MS = 30_000;
const GAPS_FILE_LINE_COUNT = 90;
const GAPS_PARTLY_LINE = 6;
const GAPS_SECOND_START = 8;
const GAPS_SECOND_END = 9;
const GAPS_THIRD_MISSED = 40;
const GAPS_THIRD_PARTLY = 41;
const GAPS_LAST_LINE = 85;
const CLEAN_LINE_COUNT = 10;
const LONG_LINE_REPEAT = 10;
const SOURCE_SCENARIO_ROOT = "_scenarios";

const MIME_TYPES = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "text/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".svg": "image/svg+xml",
  ".png": "image/png",
  ".woff2": "font/woff2",
};

function makeFixtureSource(moduleName, index) {
  const lines = [
    `public struct ${moduleName}Item${index} {`,
    `    public let value: Int`,
    `    public func doubled() -> Int {`,
    `        return value * 2`,
    `    }`,
    `}`,
  ];
  return `${lines.join("\n")}\n`;
}

function makeFileExport(filename, lineCount, coveredCount) {
  const segments = [];
  for (let line = 1; line <= lineCount; line += 1) {
    const hits = line <= coveredCount ? COVERED_HIT_COUNT : 0;
    segments.push([line, 1, hits, true, true, false]);
    segments.push([line, LINE_END_COLUMN, 0, false, false, false]);
  }
  return {
    filename,
    segments,
    branches: [],
    expansions: [],
    mcdc_records: [],
    summary: emptyFileSummary(lineCount, coveredCount),
  };
}

function writeFixtures(inputDir) {
  const sourcesDir = path.join(inputDir, "Sources");
  const files = [];
  const specs = [];
  for (let i = 1; i <= ALPHA_FILE_COUNT; i += 1) {
    const name = `Item${String(i).padStart(2, "0")}.swift`;
    const covered = ALPHA_COVERED_COUNTS[i % ALPHA_COVERED_COUNTS.length];
    specs.push({ module: "Alpha", name, index: i, covered });
  }
  specs.push({ module: "Beta", name: "BetaItem01.swift", index: 1, covered: 5 });
  specs.push({ module: "Gamma", name: "GammaItem01.swift", index: 1, covered: 3 });

  for (const spec of specs) {
    const moduleDir = path.join(sourcesDir, spec.module);
    fs.mkdirSync(moduleDir, { recursive: true });
    const filePath = path.join(moduleDir, spec.name);
    fs.writeFileSync(filePath, makeFixtureSource(spec.module, spec.index), "utf8");
    files.push(makeFileExport(filePath, LINES_PER_FILE, spec.covered));
  }

  const exportPath = path.join(inputDir, "export.json");
  fs.writeFileSync(
    exportPath,
    JSON.stringify({ data: [{ files }], type: "llvm.coverage.json.export", version: "3.0.1" }),
    "utf8",
  );
  return { sourcesDir, exportPath };
}

function emptyFileSummary(lineCount, coveredCount) {
  return {
    branches: { count: 0, covered: 0, notcovered: 0, percent: 0 },
    functions: { count: lineCount > 0 ? 1 : 0, covered: coveredCount > 0 ? 1 : 0, percent: coveredCount > 0 ? 100 : 0 },
    instantiations: { count: lineCount > 0 ? 1 : 0, covered: coveredCount > 0 ? 1 : 0, percent: coveredCount > 0 ? 100 : 0 },
    lines: { count: lineCount, covered: coveredCount, percent: lineCount > 0 ? (coveredCount / lineCount) * 100 : 0 },
    mcdc: { count: 0, covered: 0, notcovered: 0, percent: 0 },
    regions: { count: 0, covered: 0, notcovered: 0, percent: 0 },
  };
}

function makeGapsSourceFixture() {
  const lines = [
    "import Foundation",
    "// Hostile sample and entities must render inert and readable.",
    'let hostile = "<script>window.__covaneXSS = true;</script><img src=x onerror=\\"window.__covaneXSS = true\\">"',
    `let longLine = "prefix " + "${"horizontal-scroll-check-".repeat(LONG_LINE_REPEAT)}" + " suffix-end-marker"`,
    "func render(_ value: String?) -> String {",
    '    let label = value ?? "café" ?? "fallback"',
    "    if label.isEmpty {",
    '        return "empty"',
    "        // consecutive missed line keeps Gap 2 unified",
    "    }",
  ];
  for (let line = 11; line <= GAPS_FILE_LINE_COUNT; line += 1) {
    if (line === GAPS_THIRD_MISSED) {
      lines.push('    let thirdGapMissed = "gap-three"');
    } else if (line === GAPS_THIRD_PARTLY) {
      lines.push('    let thirdGapPartly = value ?? "gap-three-partly"');
    } else if (line === GAPS_LAST_LINE) {
      lines.push('    return "last-gap-line"');
    } else if (line === GAPS_FILE_LINE_COUNT) {
      lines.push("}");
    } else {
      lines.push(`    let step${String(line).padStart(2, "0")} = "ok"`);
    }
  }
  const segments = [];
  const lineEnd = (line, text) => Buffer.byteLength(text, "utf8") + 1;
  const addSpan = (line, text, hits) => {
    segments.push([line, 1, hits, true, true, false]);
    segments.push([line, lineEnd(line, text), 0, false, false, false]);
  };
  const addPartly = (line, text, token, hits) => {
    const startCol = Buffer.byteLength(text.slice(0, text.indexOf(token)), "utf8") + 1;
    segments.push([line, 1, hits, true, true, false]);
    segments.push([line, startCol, 0, true, true, false]);
    segments.push([line, lineEnd(line, text), 0, false, false, false]);
  };
  for (let i = 0; i < lines.length; i += 1) {
    const line = i + 1;
    const text = lines[i];
    if (line <= 2) continue;
    if (line === 5) addSpan(line, text, SHORTENED_HIT_COUNT);
    else if (line === GAPS_PARTLY_LINE) addPartly(line, text, '?? "fallback"', COVERED_HIT_COUNT);
    else if (line === GAPS_SECOND_START || line === GAPS_SECOND_END) addSpan(line, text, 0);
    else if (line === GAPS_THIRD_MISSED || line === GAPS_LAST_LINE) addSpan(line, text, 0);
    else if (line === GAPS_THIRD_PARTLY) addPartly(line, text, '?? "gap-three-partly"', COVERED_HIT_COUNT);
    else addSpan(line, text, COVERED_HIT_COUNT);
  }
  return { content: `${lines.join("\n")}\n`, segments, lineCount: lines.length - 2, coveredCount: lines.length - 6 };
}

function writeSourceScenarioFixtures(inputDir) {
  const sourcesDir = path.join(inputDir, "Sources");
  const demoDir = path.join(sourcesDir, "Demo");
  fs.mkdirSync(demoDir, { recursive: true });

  const gaps = makeGapsSourceFixture();
  const gapsPath = path.join(demoDir, "Gaps.swift");
  fs.writeFileSync(gapsPath, gaps.content, "utf8");

  const cleanLines = Array.from({ length: CLEAN_LINE_COUNT }, (_, i) => `let clean${i + 1} = ${i + 1}`);
  const cleanPath = path.join(demoDir, "Clean.swift");
  fs.writeFileSync(cleanPath, `${cleanLines.join("\n")}\n`, "utf8");

  const singleGapPath = path.join(demoDir, "SingleGap.swift");
  fs.writeFileSync(singleGapPath, "let covered = 1\nlet missed = 2\nlet after = 3\n", "utf8");

  const emptyPath = path.join(demoDir, "Empty.swift");
  fs.writeFileSync(emptyPath, "", "utf8");

  const files = [
    { filename: gapsPath, segments: gaps.segments, branches: [], expansions: [], mcdc_records: [], summary: emptyFileSummary(gaps.lineCount, gaps.coveredCount) },
    makeFileExport(cleanPath, CLEAN_LINE_COUNT, CLEAN_LINE_COUNT),
    {
      filename: singleGapPath,
      segments: [
        [1, 1, COVERED_HIT_COUNT, true, true, false], [1, 20, 0, false, false, false],
        [2, 1, 0, true, true, false], [2, 20, 0, false, false, false],
        [3, 1, COVERED_HIT_COUNT, true, true, false], [3, 20, 0, false, false, false],
      ],
      branches: [], expansions: [], mcdc_records: [],
      summary: emptyFileSummary(3, 2),
    },
    { filename: emptyPath, segments: [], branches: [], expansions: [], mcdc_records: [], summary: emptyFileSummary(0, 0) },
  ];
  const exportPath = path.join(inputDir, "source-export.json");
  fs.writeFileSync(
    exportPath,
    JSON.stringify({ data: [{ files }], type: "llvm.coverage.json.export", version: "3.0.1" }),
    "utf8",
  );
  const junitPath = path.join(inputDir, "failed-junit.xml");
  fs.writeFileSync(
    junitPath,
    '<testsuite name="DemoTests" tests="1" failures="1"><testcase classname="DemoTests" name="fails"><failure message="boom">failed</failure></testcase></testsuite>\n',
    "utf8",
  );
  return { sourcesDir, exportPath, junitPath };
}

async function runCovane(covaneBin, args, cwd) {
  await execFileAsync(covaneBin, args, {
    cwd,
    timeout: GENERATE_TIMEOUT_MS,
    env: { ...process.env, SOURCE_DATE_EPOCH: FIXED_EPOCH, TZ: "UTC", LC_ALL: "C.UTF-8" },
  });
}

async function generateSourceScenarios(covaneBin, outputDir, inputDir) {
  const scenarioInputDir = path.join(inputDir, "source-scenarios");
  const { sourcesDir, exportPath, junitPath } = writeSourceScenarioFixtures(scenarioInputDir);
  const baseArgs = [
    "--export", exportPath, "--sources", sourcesDir,
    "--title", FIXED_TITLE, "--commit", FIXED_COMMIT, "--subject", FIXED_SUBJECT,
  ];
  const scenariosRoot = path.join(outputDir, SOURCE_SCENARIO_ROOT);
  await runCovane(covaneBin, [...baseArgs, "--output", path.join(scenariosRoot, "source-full")], scenarioInputDir);
  await runCovane(covaneBin, [...baseArgs, "--coverage-status", "incomplete", "--junit", `unit=${junitPath}`, "--output", path.join(scenariosRoot, "source-incomplete")], scenarioInputDir);
  await runCovane(covaneBin, [...baseArgs, "--coverage-status", "incomplete", "--output", path.join(scenariosRoot, "source-incomplete-no-tests")], scenarioInputDir);
}

async function resolveCovaneBinary(repoRoot) {
  if (process.env.COVANE_BIN) {
    return path.resolve(process.env.COVANE_BIN);
  }
  await execFileAsync("swift", ["build", "--product", "covane"], {
    cwd: repoRoot,
    timeout: BUILD_TIMEOUT_MS,
  });
  return path.join(repoRoot, ".build", "debug", "covane");
}

export async function generateReportSite(outputDir, { repoRoot }) {
  const covaneBin = await resolveCovaneBinary(repoRoot);
  const inputDir = fs.mkdtempSync(path.join(os.tmpdir(), "covane-rb-input-"));
  try {
    const { sourcesDir, exportPath } = writeFixtures(inputDir);
    const missingPublished = path.join(inputDir, "no-such-published-runs");
    fs.mkdirSync(outputDir, { recursive: true });
    await runCovane(
      covaneBin,
      [
        "--export", exportPath,
        "--sources", sourcesDir,
        "--output", outputDir,
        "--title", FIXED_TITLE,
        "--commit", FIXED_COMMIT,
        "--subject", FIXED_SUBJECT,
        "--published", missingPublished,
      ],
      inputDir,
    );
    await generateSourceScenarios(covaneBin, outputDir, inputDir);
  } finally {
    fs.rmSync(inputDir, { recursive: true, force: true });
  }
}

export function startStaticServer(siteDir) {
  const root = path.resolve(siteDir);
  const server = http.createServer((req, res) => {
    if (req.method !== "GET" && req.method !== "HEAD") {
      res.writeHead(405).end();
      return;
    }
    let urlPath;
    try {
      urlPath = decodeURIComponent((req.url ?? "/").split("?")[0]);
    } catch {
      res.writeHead(400).end("Bad request");
      return;
    }
    const relative = urlPath === "/" ? "index.html" : urlPath.replace(/^\/+/, "");
    const candidate = path.resolve(root, relative);
    if (candidate !== root && !candidate.startsWith(root + path.sep)) {
      res.writeHead(403).end();
      return;
    }
    fs.stat(candidate, (err, stat) => {
      if (err || !stat.isFile()) {
        res.writeHead(404).end("Not found");
        return;
      }
      const type = MIME_TYPES[path.extname(candidate)] ?? "application/octet-stream";
      res.writeHead(200, { "Content-Type": type, "Content-Length": stat.size });
      if (req.method === "HEAD") {
        res.end();
        return;
      }
      fs.createReadStream(candidate).pipe(res);
    });
  });
  return new Promise((resolve, reject) => {
    server.once("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const address = server.address();
      if (!address || typeof address === "string") {
        reject(new Error("Unexpected server address."));
        return;
      }
      resolve({
        url: `http://127.0.0.1:${address.port}`,
        close: () => new Promise((done) => server.close(() => done())),
      });
    });
  });
}
