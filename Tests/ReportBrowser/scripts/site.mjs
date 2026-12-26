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
const LINE_END_COLUMN = 40;
const ALPHA_COVERED_COUNTS = [6, 5, 4];
const BUILD_TIMEOUT_MS = 180_000;
const GENERATE_TIMEOUT_MS = 30_000;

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
    summary: {
      branches: { count: 0, covered: 0, notcovered: 0, percent: 0 },
      functions: { count: 1, covered: coveredCount > 0 ? 1 : 0, percent: coveredCount > 0 ? 100 : 0 },
      instantiations: { count: 1, covered: coveredCount > 0 ? 1 : 0, percent: coveredCount > 0 ? 100 : 0 },
      lines: {
        count: lineCount,
        covered: coveredCount,
        percent: (coveredCount / lineCount) * 100,
      },
      mcdc: { count: 0, covered: 0, notcovered: 0, percent: 0 },
      regions: { count: 0, covered: 0, notcovered: 0, percent: 0 },
    },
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
    await execFileAsync(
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
      {
        cwd: inputDir,
        timeout: GENERATE_TIMEOUT_MS,
        env: {
          ...process.env,
          SOURCE_DATE_EPOCH: FIXED_EPOCH,
          TZ: "UTC",
          LC_ALL: "C.UTF-8",
        },
      },
    );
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
