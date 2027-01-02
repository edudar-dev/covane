import assert from "node:assert/strict";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";
import {
  formatWebCoverage,
  loadWebSources,
  markdownWebCoverage,
  measureWebCoverage,
  readCoverageRecords,
} from "./web-coverage-report.mjs";

const browserDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

const SCRIPT = "if (a) {\n  b();\n\n  c();\n}\nd();";
const BLOCK_START = SCRIPT.indexOf("{");
const BLOCK_END = SCRIPT.indexOf("}") + 1;

const range = (startOffset, endOffset, count) => ({ startOffset, endOffset, count });
const ran = range(0, SCRIPT.length, 1);
const skippedBlock = range(BLOCK_START, BLOCK_END, 0);

function measureScript(...passes) {
  const sources = { scripts: [{ name: "a.js", text: SCRIPT }], styles: [] };
  return measureWebCoverage(sources, [{ kind: "js", source: SCRIPT, passes }]).scripts[0];
}

function temporaryFolder(t) {
  const folder = fs.mkdtempSync(path.join(os.tmpdir(), "covane-rb-coverage-test-"));
  t.after(() => fs.rmSync(folder, { recursive: true, force: true }));
  return folder;
}

test("an inner range that did not run overrides the script that did", () => {
  const file = measureScript([skippedBlock, ran]);

  assert.deepEqual(file.uncoveredLines, [[1, 5]]);
});

test("a range counts as covered when any harvest ran it", () => {
  const file = measureScript([ran, skippedBlock], [ran]);

  assert.deepEqual(file.uncoveredLines, []);
  assert.equal(file.covered, file.total);
});

test("whitespace counts neither way", () => {
  const file = measureScript([ran]);

  assert.equal(file.total, SCRIPT.replace(/\s/g, "").length);
});

test("a script that never ran is reported with every line", () => {
  const file = measureScript();

  assert.equal(file.covered, 0);
  assert.deepEqual(file.uncoveredLines, [[1, 6]]);
});

test("a script that matches no file is counted", () => {
  const sources = { scripts: [{ name: "a.js", text: SCRIPT }], styles: [] };

  const coverage = measureWebCoverage(sources, [{ kind: "js", source: "other()", passes: [] }]);

  assert.equal(coverage.unmatched, 1);
});

const TOKENS = "/* colours */\n:root { --a: 0; }";
const BASE = "a { b: 0; }";
const STYLESHEET = `${TOKENS}\n${BASE}`;

function measureStyles(source, usedRule) {
  const sources = {
    scripts: [],
    styles: [{ name: "00-tokens.css", text: TOKENS }, { name: "01-base.css", text: BASE }],
  };
  const start = source.indexOf(usedRule);
  const passes = [[range(start, start + usedRule.length, 1)]];
  return measureWebCoverage(sources, [{ kind: "css", source, passes }]);
}

test("a used rule counts for the stylesheet file it came from", () => {
  const { styles } = measureStyles(STYLESHEET, BASE);

  assert.deepEqual(styles.map((file) => file.covered === file.total), [false, true]);
});

test("comments in a stylesheet count neither way", () => {
  const { styles } = measureStyles(STYLESHEET, ":root { --a: 0; }");

  assert.equal(styles[0].covered, styles[0].total);
});

test("rules appended to the stylesheet are left out", () => {
  const { styles, unmatched } = measureStyles(`${STYLESHEET}\n:root { --c: 0; }`, BASE);

  assert.equal(unmatched, 0);
  assert.equal(styles[1].covered, styles[1].total);
});

test("a stylesheet that does not start with the source files is counted", () => {
  const { unmatched } = measureStyles("p {}", "p {}");

  assert.equal(unmatched, 1);
});

test("the report lists stylesheets without line numbers", () => {
  const coverage = {
    scripts: [],
    styles: [{ name: "01-base.css", covered: 1, total: 4, uncoveredLines: [[2, 3]] }],
    unmatched: 0,
  };

  assert.match(formatWebCoverage(coverage), /^ {2}01-base\.css +25\.0%$/m);
});

test("sources are read as the embedder writes them", (t) => {
  const webDir = temporaryFolder(t);
  fs.mkdirSync(path.join(webDir, "Scripts"));
  fs.mkdirSync(path.join(webDir, "Styles"));
  fs.writeFileSync(path.join(webDir, "Scripts", "b.js"), "one();\r\ntwo();\r\n");
  fs.writeFileSync(path.join(webDir, "Scripts", "a.js"), "zero();\n\n");

  const { scripts } = loadWebSources(webDir);

  assert.deepEqual(scripts, [
    { name: "a.js", text: "zero();\n" },
    { name: "b.js", text: "one();\ntwo();" },
  ]);
});

test("records from every worker are read", (t) => {
  const resultsDir = temporaryFolder(t);
  for (const worker of [0, 1]) {
    const record = { kind: "js", source: `${worker}`, passes: [] };
    fs.writeFileSync(path.join(resultsDir, `worker-${worker}.json`), JSON.stringify([record]));
  }

  const records = readCoverageRecords(resultsDir);

  assert.deepEqual(records.map((record) => record.source).sort(), ["0", "1"]);
});

test("the report lists each script's percentage and uncovered lines", () => {
  const coverage = {
    scripts: [{ name: "a.js", covered: 2, total: 3, uncoveredLines: [[2, 4], [7, 7]] }],
    styles: [],
    unmatched: 0,
  };

  assert.match(formatWebCoverage(coverage), /a\.js +66\.6% +uncovered lines 2-4, 7$/m);
});

test("warns about unmatched sources in the text report", () => {
  const coverage = {
    scripts: [{ name: "a.js", covered: 1, total: 1, uncoveredLines: [] }],
    styles: [],
    unmatched: 1,
  };

  assert.match(
    formatWebCoverage(coverage),
    /^Warning: 1 scripts or stylesheets that ran match no source file\.$/m,
  );
});

const file = (name, covered, total) => ({ name, covered, total, uncoveredLines: [] });
const MEASURED = {
  scripts: [file("a.js", 2, 3), file("b.js", 1, 1)],
  styles: [file("01-base.css", 1, 4)],
  unmatched: 0,
};

test("writes a Markdown table of the shares by kind and file", () => {
  const report = markdownWebCoverage(MEASURED);

  assert.match(report, /^\| \*\*Scripts\*\* \| \*\*75\.0%\*\* \|\n\| a\.js \| 66\.6% \|\n\| b\.js \| 100\.0% \|$/m);
  assert.match(report, /^\| \*\*Stylesheets\*\* \| \*\*25\.0%\*\* \|\n\| 01-base\.css \| 25\.0% \|$/m);
  assert.doesNotMatch(report, /Warning/);
});

test("warns about unmatched sources in the Markdown report", () => {
  const report = markdownWebCoverage({ ...MEASURED, unmatched: 2 });

  assert.match(report, /^Warning: 2 scripts or stylesheets that ran match no source file\.$/m);
});

test("every Chromium spec takes its test function from the coverage fixture", () => {
  const specs = fs.readdirSync(browserDir).filter((name) => name.endsWith(".spec.ts"));
  const missing = specs
    .filter((name) => name !== "webkit-checks.spec.ts")
    .filter((name) => !/import \{[^}]*\btest\b[^}]*\} from "\.\/web-coverage\.js"/.test(
      fs.readFileSync(path.join(browserDir, name), "utf8"),
    ));

  assert.deepEqual(missing, []);
});
