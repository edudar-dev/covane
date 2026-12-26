import { execFile } from "node:child_process";
import fs from "node:fs";
import http from "node:http";
import os from "node:os";
import path from "node:path";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);

const FIXED_EPOCH = "1781524800"; // 2026-06-15T12:00:00Z
const EARLIER_EPOCH = "1781438400"; // 2026-06-14T12:00:00Z
const FIXED_COMMIT = "a1b2c3d";
const EARLIER_COMMIT = "1111111";
const LATEST_COMMIT = "2222222";
const FIXED_SUBJECT = "Pilot layout report";
const FIXED_TITLE = "Covane Pilot";
const LONG_THEMED_TITLE = "Extraordinarily Long Project Title For Responsive Header Fitting";
const HOSTILE_SUBJECT =
  '<script>window.__covaneXSS = true;</script><img src=x onerror="window.__covaneXSS = true"> & "quoted"';
const HOSTILE_TITLE = 'Kit <script>window.__covaneTitleXSS = true;</script> & Co';
const ALPHA_FILE_COUNT = 36;
const LINES_PER_FILE = 6;
const TREE_LINES_PER_FILE = 10;
const TREE_REGIONS_PER_FILE = 4;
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
const FAILURE_WRAP_REPEAT = 10;
const LONG_TEST_NAME_REPEAT = 14;
const LONG_NAMES_CASE_COUNT = 5;
const SCENARIO_ROOT = "_scenarios";
const UNAVAILABLE_COMMIT = "3333333";
const UNAVAILABLE_EPOCH = "1781611200"; // 2026-06-16T12:00:00Z
const CUSTOM_ICON_SVG =
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 16 16"><rect width="16" height="16" fill="#651a60"/></svg>';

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
    summary: linesOnlySummary(lineCount, coveredCount),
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

function linesOnlySummary(lineCount, coveredCount) {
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
  const lineEnd = (text) => Buffer.byteLength(text, "utf8") + 1;
  const addSpan = (line, text, hits) => {
    segments.push([line, 1, hits, true, true, false]);
    segments.push([line, lineEnd(text), 0, false, false, false]);
  };
  const addPartly = (line, text, token, hits) => {
    const startCol = Buffer.byteLength(text.slice(0, text.indexOf(token)), "utf8") + 1;
    segments.push([line, 1, hits, true, true, false]);
    segments.push([line, startCol, 0, true, true, false]);
    segments.push([line, lineEnd(text), 0, false, false, false]);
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
    { filename: gapsPath, segments: gaps.segments, branches: [], expansions: [], mcdc_records: [], summary: linesOnlySummary(gaps.lineCount, gaps.coveredCount) },
    makeFileExport(cleanPath, CLEAN_LINE_COUNT, CLEAN_LINE_COUNT),
    {
      filename: singleGapPath,
      segments: [
        [1, 1, COVERED_HIT_COUNT, true, true, false], [1, 20, 0, false, false, false],
        [2, 1, 0, true, true, false], [2, 20, 0, false, false, false],
        [3, 1, COVERED_HIT_COUNT, true, true, false], [3, 20, 0, false, false, false],
      ],
      branches: [], expansions: [], mcdc_records: [],
      summary: linesOnlySummary(3, 2),
    },
    { filename: emptyPath, segments: [], branches: [], expansions: [], mcdc_records: [], summary: linesOnlySummary(0, 0) },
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

function metricSummary(count, covered) {
  return {
    count,
    covered,
    notcovered: count - covered,
    percent: count > 0 ? (covered / count) * 100 : 0,
  };
}

function makeTreeFileExport(filePath, spec) {
  const segments = [];
  for (let line = 1; line <= TREE_LINES_PER_FILE; line += 1) {
    const hits = line <= spec.lines ? COVERED_HIT_COUNT : 0;
    segments.push([line, 1, hits, true, true, false]);
    segments.push([line, LINE_END_COLUMN, 0, false, false, false]);
  }
  const regionCount = spec.regions !== undefined ? TREE_REGIONS_PER_FILE : 0;
  const regionCovered = spec.regions ?? 0;
  const branches = spec.branches ?? [];
  const mcdc = spec.mcdc ?? [];
  return {
    filename: filePath,
    segments,
    branches,
    expansions: [],
    mcdc_records: mcdc,
    summary: {
      branches: metricSummary(branches.length * 2, branches.reduce((n, b) => n + (b[4] > 0 ? 1 : 0) + (b[5] > 0 ? 1 : 0), 0)),
      functions: metricSummary(1, spec.lines > 0 ? 1 : 0),
      instantiations: metricSummary(1, spec.lines > 0 ? 1 : 0),
      lines: { count: TREE_LINES_PER_FILE, covered: spec.lines, percent: (spec.lines / TREE_LINES_PER_FILE) * 100 },
      mcdc: metricSummary(0, 0),
      regions: metricSummary(regionCount, regionCovered),
    },
  };
}

function writeCoverageTreeExport(baseDir, name, specs) {
  const sourcesDir = path.join(baseDir, "Sources");
  const files = [];
  const content = Array.from({ length: TREE_LINES_PER_FILE }, (_, i) => `let line${i + 1} = ${i + 1}`).join("\n") + "\n";
  for (const spec of specs) {
    const filePath = path.join(sourcesDir, spec.path);
    fs.mkdirSync(path.dirname(filePath), { recursive: true });
    fs.writeFileSync(filePath, content, "utf8");
    files.push(makeTreeFileExport(filePath, spec));
  }
  const exportPath = path.join(baseDir, `${name}.json`);
  fs.writeFileSync(
    exportPath,
    JSON.stringify({ data: [{ files }], type: "llvm.coverage.json.export", version: "3.0.1" }),
    "utf8",
  );
  return { sourcesDir, exportPath };
}

async function runCovane(covaneBin, args, cwd, epoch = FIXED_EPOCH) {
  await execFileAsync(covaneBin, args, {
    cwd,
    timeout: GENERATE_TIMEOUT_MS,
    env: { ...process.env, SOURCE_DATE_EPOCH: epoch, TZ: "UTC", LC_ALL: "C.UTF-8" },
  });
}

async function generateCoverageScenarios(covaneBin, outputDir, inputDir) {
  const covDir = path.join(inputDir, "coverage-scenarios");
  const scenariosRoot = path.join(outputDir, SCENARIO_ROOT);
  const linkedRoot = path.join(scenariosRoot, "linked");
  const stageEarlier = path.join(covDir, "stage-earlier");
  const stageLatest = path.join(covDir, "stage-latest");

  const passingJunit = path.join(covDir, "pass-junit.xml");
  fs.mkdirSync(covDir, { recursive: true });
  fs.writeFileSync(
    passingJunit,
    '<testsuite name="CoreTests" tests="1" failures="0"><testcase classname="CoreTests" name="passes" time="0.01"/></testsuite>\n',
    "utf8",
  );
  const failedJunit = path.join(covDir, "fail-junit.xml");
  fs.writeFileSync(
    failedJunit,
    '<testsuite name="CoreTests" tests="2" failures="2"><testcase classname="CoreTests" name="one"><failure message="a">a</failure></testcase><testcase classname="CoreTests" name="two"><failure message="b">b</failure></testcase></testsuite>\n',
    "utf8",
  );

  const earlier = writeCoverageTreeExport(covDir, "earlier", [
    { path: "apple/App.swift", lines: 8, regions: 2 },
    { path: "Beta/Other/Low.swift", lines: 6, regions: 2 },
    { path: "Beta/Sub/Leaf.swift", lines: 7, regions: 2 },
    { path: "Zebra/Z.swift", lines: 5, regions: 2 },
    { path: "Root.swift", lines: 6, regions: 2 },
  ]);
  const latest = writeCoverageTreeExport(covDir, "latest", [
    {
      path: "apple/App.swift", lines: 10, regions: 4,
      branches: [[1, 1, 1, 5, 2, 1, 0, 0, 6]],
      mcdc: [[1, 1, 1, 5, 2, 1, 0, 0, 5, [true, true]]],
    },
    { path: "Beta/Other/Low.swift", lines: 4, regions: 1 },
    {
      path: "Beta/Sub/Leaf.swift", lines: 8, regions: 3,
      branches: [[1, 1, 1, 5, 1, 0, 0, 0, 6]],
      mcdc: [[1, 1, 1, 5, 1, 0, 0, 0, 5, [true, false]]],
    },
    { path: "Beta/Sub/Alpha.swift", lines: 9 },
    { path: "Beta/Top.swift", lines: 6, regions: 2 },
    { path: "Zebra/Z.swift", lines: 5, regions: 2 },
    { path: "Root.swift", lines: 7, regions: 3 },
  ]);

  fs.mkdirSync(linkedRoot, { recursive: true });
  await runCovane(covaneBin, [
    "--export", earlier.exportPath, "--sources", earlier.sourcesDir, "--output", stageEarlier,
    "--title", "Linked App", "--commit", EARLIER_COMMIT, "--subject", "Earlier baseline run",
    "--junit", `unit=${passingJunit}`, "--published", linkedRoot,
  ], covDir, EARLIER_EPOCH);
  await runCovane(covaneBin, [
    "publish", "--site", stageEarlier, "--output", linkedRoot, "--title", "Linked App",
    "--commit", EARLIER_COMMIT, "--subject", "Earlier baseline run", "--tests-outcome", "success",
  ], covDir, EARLIER_EPOCH);

  await runCovane(covaneBin, [
    "--export", latest.exportPath, "--sources", latest.sourcesDir, "--output", stageLatest,
    "--title", "Linked App", "--commit", LATEST_COMMIT, "--subject", "Latest rich coverage run",
    "--junit", `unit=${passingJunit}`, "--published", linkedRoot,
  ], covDir, FIXED_EPOCH);
  await runCovane(covaneBin, [
    "publish", "--site", stageLatest, "--output", linkedRoot, "--title", "Linked App",
    "--commit", LATEST_COMMIT, "--subject", "Latest rich coverage run", "--tests-outcome", "success",
  ], covDir, FIXED_EPOCH);

  const iconPath = path.join(covDir, "custom-logo.svg");
  fs.writeFileSync(iconPath, CUSTOM_ICON_SVG, "utf8");
  const configPath = path.join(covDir, "covane.json");
  fs.writeFileSync(configPath, JSON.stringify({
    hue: 320,
    coverageThresholds: { high: 80, medium: 60 },
    light: { page: "#fffafa", link: "#651a60", high: "#0b6b50", partial: "#8a5200", low: "#a11d2f" },
    dark: { page: "#181018", link: "#f2b3eb", high: "#5ce0b0", partial: "#f0c050", low: "#ff8f8f" },
    icon: "custom-logo.svg",
  }), "utf8");
  await runCovane(covaneBin, [
    "--export", latest.exportPath, "--sources", latest.sourcesDir,
    "--output", path.join(scenariosRoot, "coverage-themed"),
    "--config", configPath, "--title", LONG_THEMED_TITLE,
    "--commit", FIXED_COMMIT, "--subject", HOSTILE_SUBJECT,
  ], covDir);

  await runCovane(covaneBin, [
    "--export", latest.exportPath, "--sources", latest.sourcesDir,
    "--output", path.join(scenariosRoot, "coverage-incomplete"),
    "--baseline", path.join(stageEarlier, "totals.json"),
    "--coverage-status", "incomplete", "--junit", `unit=${failedJunit}`,
    "--title", HOSTILE_TITLE, "--commit", FIXED_COMMIT, "--subject", "Partial coverage run",
  ], covDir);
}

async function generateTestsAndUnavailableScenarios(covaneBin, outputDir, inputDir) {
  const dir = path.join(inputDir, "tests-scenarios");
  const scenariosRoot = path.join(outputDir, SCENARIO_ROOT);
  fs.mkdirSync(dir, { recursive: true });

  const fixture = writeCoverageTreeExport(dir, "minimal", [{ path: "App/Core.swift", lines: 8, regions: 2 }]);
  const emptyXml = path.join(dir, "empty.xml");
  fs.writeFileSync(emptyXml, "<testsuite/>\n", "utf8");

  const longToken = "unbroken-failure-output-".repeat(FAILURE_WRAP_REPEAT);
  const unitXml = path.join(dir, "unit.xml");
  fs.writeFileSync(
    unitXml,
    [
      '<testsuite name="Tests" tests="7" failures="2" skipped="1">',
      '  <testcase classname="Alpha.Core.Parser" name="parsesValid()" time="1.2"/>',
      `  <testcase classname="Alpha.Core.Parser" name="rejectsEmpty()" time="0.9"><failure message="&lt;script&gt;window.__covaneXSS = true;&lt;/script&gt;&lt;img src=x onerror=&quot;window.__covaneXSS = true&quot;&gt; &amp; &quot;quoted&quot;">${longToken}\nSources/Parser.swift:42</failure></testcase>`,
      '  <testcase classname="Alpha.Core.Lexer" name="scansTokens()" time="0.7"/>',
      '  <testcase classname="Alpha.Core.Lexer" name="skipsOnLinux()"><skipped message="Needs &lt;Linux&gt; &amp; macOS"/></testcase>',
      '  <testcase classname="Alpha" name="boots()" time="0.001"/>',
      '  <testcase classname="Shared" name="unitOnly()" time="0.003"/>',
      '  <testcase classname="NoDetails" name="failsQuietly()" time="1.5"><failure message="Boom without trace"/></testcase>',
      "</testsuite>",
    ].join("\n") + "\n",
    "utf8",
  );

  const smokeXml = path.join(dir, "smoke.xml");
  fs.writeFileSync(
    smokeXml,
    [
      '<testsuite name="Smoke" tests="4" failures="0">',
      '  <testcase classname="smoke_pkg::deep::slow_suite" name="slowestInCollapsedSuite()" time="12.5"/>',
      '  <testcase classname="smoke_pkg::deep::fast_suite" name="quickCheck()" time="0.002"/>',
      '  <testcase classname="Shared" name="smokeCheck()" time="0.05"/>',
      '  <testcase classname="standalone_smoke" name="runsFast()" time="0.1"/>',
      "</testsuite>",
    ].join("\n") + "\n",
    "utf8",
  );

  const iosXml = path.join(dir, "ios.xml");
  fs.writeFileSync(
    iosXml,
    '<testsuite name="IOS" tests="1" failures="0"><testcase classname="API.Client" name="fetches()" time="0.02"/></testsuite>\n',
    "utf8",
  );

  const longSegment = "VeryLongWrappingTestCaseNameSegment ".repeat(LONG_TEST_NAME_REPEAT).trim();
  const longCases = Array.from({ length: LONG_NAMES_CASE_COUNT }, (_, i) =>
    `  <testcase classname="LongNames.Suite" name="case${i + 1} ${longSegment}" time="${(0.4 + i * 0.01).toFixed(2)}"/>`,
  );
  const longNamesXml = path.join(dir, "long-names.xml");
  fs.writeFileSync(
    longNamesXml,
    [`<testsuite name="LongNames" tests="${LONG_NAMES_CASE_COUNT}" failures="0">`, ...longCases, "</testsuite>"].join("\n") + "\n",
    "utf8",
  );

  const timingPath = path.join(dir, "timing.json");
  fs.writeFileSync(
    timingPath,
    JSON.stringify({
      elapsedSeconds: 18.5,
      groups: [
        { label: "unit & fast", elapsedSeconds: 3.2 },
        { label: "smoke", elapsedSeconds: 13.0 },
      ],
    }),
    "utf8",
  );

  const baselinePath = path.join(dir, "baseline-totals.json");
  fs.writeFileSync(
    baselinePath,
    JSON.stringify({
      formatVersion: 1,
      commit: EARLIER_COMMIT,
      date: "2026-06-14T12:00:00Z",
      lines: { covered: 8, total: 10 },
      modules: [],
      tests: { total: 8, failed: 0, skipped: 0 },
      elapsedTestSeconds: 20.0,
      testGroups: [
        { label: "unit & fast", counts: { total: 6, failed: 0, skipped: 0 }, elapsedSeconds: 2.0 },
      ],
    }),
    "utf8",
  );

  const baseArgs = ["--export", fixture.exportPath, "--sources", fixture.sourcesDir, "--title", FIXED_TITLE, "--commit", FIXED_COMMIT];
  await runCovane(covaneBin, [
    ...baseArgs, "--subject", "Grouped test failures",
    "--junit", `empty-first=${emptyXml}`,
    "--junit", `unit & fast=${unitXml}`,
    "--junit", `smoke=${smokeXml}`,
    "--junit", `iOS & API=${iosXml}`,
    "--junit", `long-names=${longNamesXml}`,
    "--test-timing", timingPath,
    "--baseline", baselinePath,
    "--output", path.join(scenariosRoot, "tests-failed"),
  ], dir);

  const passingXml = path.join(dir, "passing.xml");
  fs.writeFileSync(
    passingXml,
    [
      '<testsuite name="Passing" tests="3" failures="0">',
      '  <testcase classname="Alpha.One" name="first()" time="0.25"/>',
      '  <testcase classname="Alpha.Two" name="second()" time="1.25"/>',
      '  <testcase classname="Beta" name="third()" time="0.5"/>',
      "</testsuite>",
    ].join("\n") + "\n",
    "utf8",
  );
  await runCovane(covaneBin, [
    ...baseArgs, "--subject", "All tests pass",
    "--junit", `empty-first=${emptyXml}`,
    "--junit", `unit=${passingXml}`,
    "--output", path.join(scenariosRoot, "tests-passing"),
  ], dir);

  await runCovane(covaneBin, [
    ...baseArgs, "--subject", "Empty test run",
    "--junit", emptyXml,
    "--output", path.join(scenariosRoot, "tests-empty"),
  ], dir);

  const intermediateXml = path.join(dir, "intermediate.xml");
  fs.writeFileSync(
    intermediateXml,
    [
      '<testsuite name="Intermediate" tests="2" failures="1">',
      '  <testcase classname="ExampleTests.Parent" name="failingCase()" time="0.002"><failure message="Direct failure">Parent.swift:12</failure></testcase>',
      '  <testcase classname="ExampleTests.Parent.Child" name="passingCase()" time="0.002"/>',
      "</testsuite>",
    ].join("\n") + "\n",
    "utf8",
  );
  await runCovane(covaneBin, [
    ...baseArgs, "--subject", "Intermediate package failure",
    "--junit", `unit=${intermediateXml}`,
    "--output", path.join(scenariosRoot, "tests-intermediate"),
  ], dir);

  const unavailableLinkedRoot = path.join(scenariosRoot, "unavailable-linked");
  const stageGood = path.join(dir, "stage-good");
  fs.mkdirSync(unavailableLinkedRoot, { recursive: true });
  await runCovane(covaneBin, [
    "--export", fixture.exportPath, "--sources", fixture.sourcesDir, "--output", stageGood,
    "--title", "Unavailable Demo", "--commit", EARLIER_COMMIT, "--subject", "Last good coverage",
    "--junit", `unit=${passingXml}`, "--published", unavailableLinkedRoot,
  ], dir, EARLIER_EPOCH);
  await runCovane(covaneBin, [
    "publish", "--site", stageGood, "--output", unavailableLinkedRoot, "--title", "Unavailable Demo",
    "--commit", EARLIER_COMMIT, "--subject", "Last good coverage", "--tests-outcome", "success",
  ], dir, EARLIER_EPOCH);
  // publish regenerates UnavailableSite when --tests-outcome failure --report-outcome skipped;
  // --site is unused on that path.
  await runCovane(covaneBin, [
    "publish", "--site", path.join(dir, "unused-site"), "--output", unavailableLinkedRoot, "--title", "Unavailable Demo",
    "--commit", UNAVAILABLE_COMMIT, "--subject", "Broken build", "--tests-outcome", "failure",
    "--report-outcome", "skipped", "--run-url", "https://ci.example/runs/42", "--junit", `unit=${unitXml}`,
  ], dir, UNAVAILABLE_EPOCH);

  await runCovane(covaneBin, [
    "unavailable", "--output", path.join(scenariosRoot, "unavailable-empty"),
    "--reason", "<Tests> did not run & failed",
    "--title", HOSTILE_TITLE, "--commit", FIXED_COMMIT, "--subject", HOSTILE_SUBJECT,
  ], dir);
}

async function generateSourceScenarios(covaneBin, outputDir, inputDir) {
  const scenarioInputDir = path.join(inputDir, "source-scenarios");
  const { sourcesDir, exportPath, junitPath } = writeSourceScenarioFixtures(scenarioInputDir);
  const baseArgs = [
    "--export", exportPath, "--sources", sourcesDir,
    "--title", FIXED_TITLE, "--commit", FIXED_COMMIT, "--subject", FIXED_SUBJECT,
  ];
  const scenariosRoot = path.join(outputDir, SCENARIO_ROOT);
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
    await generateCoverageScenarios(covaneBin, outputDir, inputDir);
    await generateTestsAndUnavailableScenarios(covaneBin, outputDir, inputDir);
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
