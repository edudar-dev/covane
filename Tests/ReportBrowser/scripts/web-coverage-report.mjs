import fs from "node:fs";
import path from "node:path";

const PERCENT = 100;
const PERCENT_STEPS = 10;

function readSources(folder, extension) {
  return fs
    .readdirSync(folder)
    .filter((name) => path.extname(name) === extension)
    .sort()
    .map((name) => ({
      name,
      // As `EmbedWebAssets` reads them, so the text equals what the report embeds.
      text: fs.readFileSync(path.join(folder, name), "utf8").replace(/\r\n/g, "\n").replace(/\n$/, ""),
    }));
}

/** The scripts and stylesheets as `EmbedWebAssets` embeds them, in filename order. */
export function loadWebSources(webDir) {
  return {
    scripts: readSources(path.join(webDir, "Scripts"), ".js"),
    styles: readSources(path.join(webDir, "Styles"), ".css"),
  };
}

/** The records every test worker wrote to `resultsDir`. */
export function readCoverageRecords(resultsDir) {
  return fs
    .readdirSync(resultsDir)
    .flatMap((name) => JSON.parse(fs.readFileSync(path.join(resultsDir, name), "utf8")));
}

/** Marks in `covered` what one harvest ran; V8 nests ranges, so the innermost one decides. */
function markCovered(covered, ranges) {
  const ran = new Uint8Array(covered.length);
  const outermostFirst = [...ranges].sort(
    (a, b) => a.startOffset - b.startOffset || b.endOffset - a.endOffset,
  );
  for (const { startOffset, endOffset, count } of outermostFirst) {
    ran.fill(count > 0 ? 1 : 0, startOffset, endOffset);
  }
  ran.forEach((isRun, offset) => {
    if (isRun) covered[offset] = 1;
  });
}

function measureFile(name, text, covered) {
  const file = { name, covered: 0, total: 0, uncoveredLines: [] };
  let offset = 0;
  let openRange = null;
  text.split("\n").forEach((line, index) => {
    let counted = 0;
    let missed = 0;
    for (let column = 0; column < line.length; column += 1) {
      if (/\s/.test(line[column])) continue;
      counted += 1;
      if (!covered[offset + column]) missed += 1;
    }
    offset += line.length + 1;
    file.total += counted;
    file.covered += counted - missed;
    // A blank line neither ends an uncovered range nor starts one.
    if (counted === 0) return;
    if (missed === 0) {
      openRange = null;
    } else if (openRange) {
      openRange[1] = index + 1;
    } else {
      openRange = [index + 1, index + 1];
      file.uncoveredLines.push(openRange);
    }
  });
  return file;
}

/** Blanks comments, keeping every other offset, so that they count neither way. */
function withoutComments(css) {
  return css.replace(/\/\*[\s\S]*?\*\//g, (comment) => comment.replace(/[^\n]/g, " "));
}

/**
 * Coverage of each source file. A record is `{ kind, source, passes }`: the text Chromium ran
 * or applied, and one list of `{ startOffset, endOffset, count }` per harvest of it.
 */
export function measureWebCoverage(sources, records) {
  const coveredScripts = sources.scripts.map((script) => new Uint8Array(script.text.length));
  // `report.css` is the files joined as `EmbedWebAssets` joins them, then any project rules.
  const stylesheet = sources.styles.map((style) => style.text).join("\n");
  const coveredStylesheet = new Uint8Array(stylesheet.length);
  let unmatched = 0;
  for (const { kind, source, passes } of records) {
    if (kind === "js") {
      const index = sources.scripts.findIndex((script) => script.text === source);
      if (index < 0) unmatched += 1;
      else for (const ranges of passes) markCovered(coveredScripts[index], ranges);
    } else if (source.startsWith(stylesheet)) {
      const covered = new Uint8Array(source.length);
      for (const ranges of passes) markCovered(covered, ranges);
      covered.subarray(0, stylesheet.length).forEach((isUsed, offset) => {
        if (isUsed) coveredStylesheet[offset] = 1;
      });
    } else {
      unmatched += 1;
    }
  }
  let start = 0;
  const styles = sources.styles.map(({ name, text }) => {
    const covered = coveredStylesheet.subarray(start, start + text.length);
    start += text.length + 1;
    return measureFile(name, withoutComments(text), covered);
  });
  return {
    scripts: sources.scripts.map(({ name, text }, index) => measureFile(name, text, coveredScripts[index])),
    styles,
    unmatched,
  };
}

/** Rounded down, so that a file with anything uncovered never reads as 100%. */
function formatPercent(covered, total) {
  const percent = total === 0 ? PERCENT : (covered / total) * PERCENT;
  return `${(Math.floor(percent * PERCENT_STEPS) / PERCENT_STEPS).toFixed(1)}%`;
}

/** One share for all of `files` together. */
function formatTotal(files) {
  const sum = (key) => files.reduce((total, file) => total + file[key], 0);
  return formatPercent(sum("covered"), sum("total"));
}

function unmatchedWarning(count) {
  return `Warning: ${count} scripts or stylesheets that ran match no source file.`;
}

function formatLines(ranges) {
  return ranges.map(([from, to]) => (from === to ? `${from}` : `${from}-${to}`)).join(", ");
}

function formatSection(title, files, nameWidth, showLines) {
  const rows = files.map((file) => {
    const row = `  ${file.name.padEnd(nameWidth)}  ${formatPercent(file.covered, file.total).padStart(6)}`;
    return showLines && file.uncoveredLines.length > 0
      ? `${row}  uncovered lines ${formatLines(file.uncoveredLines)}`
      : row;
  });
  return [`${title}: ${formatTotal(files)}`, ...rows];
}

export function formatWebCoverage(coverage) {
  const nameWidth = Math.max(...[...coverage.scripts, ...coverage.styles].map((file) => file.name.length));
  const lines = [
    "Web runtime coverage (Chromium, reporting only)",
    ...formatSection("Scripts", coverage.scripts, nameWidth, true),
    ...formatSection("Stylesheets", coverage.styles, nameWidth, false),
  ];
  if (coverage.unmatched > 0) lines.push(unmatchedWarning(coverage.unmatched));
  return `${lines.join("\n")}\n`;
}

function markdownRows(title, files) {
  return [
    `| **${title}** | **${formatTotal(files)}** |`,
    ...files.map((file) => `| ${file.name} | ${formatPercent(file.covered, file.total)} |`),
  ];
}

/** The shares as Markdown for a job summary; the uncovered lines stay in the text report. */
export function markdownWebCoverage(coverage) {
  const lines = [
    "## Web runtime coverage",
    "",
    "Chromium, reporting only. The job log lists the uncovered script lines.",
    "",
    "| File | Covered |",
    "|---|---|",
    ...markdownRows("Scripts", coverage.scripts),
    ...markdownRows("Stylesheets", coverage.styles),
  ];
  if (coverage.unmatched > 0) lines.push("", unmatchedWarning(coverage.unmatched));
  return `${lines.join("\n")}\n`;
}
