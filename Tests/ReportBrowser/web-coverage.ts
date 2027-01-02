/**
 * The `test` every Chromium spec uses. With `REPORT_WEB_COVERAGE=1` it records which parts of
 * the report's scripts and stylesheets ran; without it, it is Playwright's own.
 *
 * It reads coverage over CDP, not `page.coverage`: Chromium drops the coverage of a document
 * the page leaves, so it has to be harvested before every navigation.
 */
import fs from "node:fs";
import path from "node:path";
import { test as base, type Browser, type BrowserContext, type CDPSession, type Page } from "@playwright/test";

export { expect, type Locator, type Page } from "@playwright/test";

interface Range {
  startOffset: number;
  endOffset: number;
  count: number;
}

type Kind = "js" | "css";

/** What one worker saw run, as `measureWebCoverage` reads it once serialized. */
export class CoverageRecords {
  private readonly passes = new Map<string, Set<string>>();

  add(kind: Kind, source: string, ranges: Range[]): void {
    const key = JSON.stringify([kind, source]);
    const passes = this.passes.get(key) ?? new Set<string>();
    passes.add(JSON.stringify(ranges));
    this.passes.set(key, passes);
  }

  toJSON(): { kind: Kind; source: string; passes: Range[][] }[] {
    return [...this.passes].map(([key, passes]) => {
      const [kind, source] = JSON.parse(key) as [Kind, string];
      return { kind, source, passes: [...passes].map((ranges) => JSON.parse(ranges) as Range[]) };
    });
  }
}

/** Records one page's coverage until the returned harvest is last called. */
async function recordPage(page: Page, records: CoverageRecords, isScripted: boolean): Promise<() => Promise<void>> {
  const session: CDPSession = await page.context().newCDPSession(page);
  const sources = new Map<string, Promise<string>>();
  const keepSource = (id: string, text: Promise<string>) => {
    // Rejections surface in the harvest that needs the text.
    text.catch(() => {});
    sources.set(id, text);
  };
  session.on("Debugger.scriptParsed", ({ scriptId, url }) => {
    if (url) keepSource(scriptId, session.send("Debugger.getScriptSource", { scriptId }).then((r) => r.scriptSource));
  });
  session.on("CSS.styleSheetAdded", ({ header: { styleSheetId, sourceURL } }) => {
    if (sourceURL) keepSource(styleSheetId, session.send("CSS.getStyleSheetText", { styleSheetId }).then((r) => r.text));
  });

  const harvest = async (): Promise<void> => {
    const [scripts, styles] = await Promise.all([
      isScripted ? session.send("Profiler.takePreciseCoverage").then((r) => r.result) : [],
      session.send("CSS.takeCoverageDelta").then((r) => r.coverage),
    ]);
    for (const { scriptId, functions } of scripts) {
      const source = await sources.get(scriptId);
      if (source !== undefined) records.add("js", source, functions.flatMap((f) => f.ranges));
    }
    const usedRules = new Map<string, Range[]>();
    for (const { styleSheetId, startOffset, endOffset, used } of styles) {
      const ranges = usedRules.get(styleSheetId) ?? [];
      if (used) ranges.push({ startOffset, endOffset, count: 1 });
      usedRules.set(styleSheetId, ranges);
    }
    for (const [styleSheetId, ranges] of usedRules) {
      const source = await sources.get(styleSheetId);
      if (source !== undefined) records.add("css", source, ranges);
    }
  };

  await session.send("DOM.enable");
  await session.send("CSS.enable");
  await session.send("CSS.startRuleUsageTracking");
  if (isScripted) {
    await session.send("Profiler.enable");
    await session.send("Profiler.startPreciseCoverage", { callCount: true, detailed: true });
    await session.send("Debugger.enable");
    // Holds a page about to be left by a link or a script until it has been harvested.
    await page.addInitScript(() => addEventListener("beforeunload", () => { debugger; }));
    session.on("Debugger.paused", () => {
      void harvest()
        .finally(() => {
          if (!page.isClosed()) return session.send("Debugger.resume");
        })
        .catch((error: unknown) => {
          if (!page.isClosed()) console.warn(`Web coverage lost before a navigation: ${String(error)}`);
        });
    });
  }

  // Chromium gives up on a paused page after a moment when the test itself navigates, so
  // harvest first and let the page go without pausing.
  const harvestThen = async <Result>(navigate: () => Promise<Result>): Promise<Result> => {
    await harvest();
    if (isScripted) await session.send("Debugger.setSkipAllPauses", { skip: true });
    try {
      return await navigate();
    } finally {
      if (isScripted) await session.send("Debugger.setSkipAllPauses", { skip: false });
    }
  };
  const goto = page.goto.bind(page);
  page.goto = (url, options) => harvestThen(() => goto(url, options));
  const reload = page.reload.bind(page);
  page.reload = (options) => harvestThen(() => reload(options));

  const harvestIfOpen = async (): Promise<void> => {
    if (!page.isClosed()) await harvest();
  };
  const close = page.close.bind(page);
  page.close = async (closeOptions) => {
    try {
      await harvestIfOpen();
    } finally {
      await close(closeOptions);
    }
  };
  return harvestIfOpen;
}

/**
 * Records every page of every context the browser makes, the test's own `page` included,
 * harvesting each before its context closes. Returns the undo.
 */
export function recordContexts(browser: Browser, records: CoverageRecords, isScriptedByDefault: boolean): () => void {
  const newContext = browser.newContext;
  browser.newContext = async (options) => {
    const context: BrowserContext = await newContext.call(browser, options);
    const harvests: (() => Promise<void>)[] = [];
    const newPage = context.newPage.bind(context);
    context.newPage = async () => {
      const page = await newPage();
      harvests.push(await recordPage(page, records, options?.javaScriptEnabled ?? isScriptedByDefault));
      return page;
    };
    const close = context.close.bind(context);
    context.close = async (closeOptions) => {
      try {
        await Promise.all(harvests.map((harvest) => harvest()));
      } finally {
        await close(closeOptions);
      }
    };
    return context;
  };
  return () => {
    browser.newContext = newContext;
  };
}

function withCoverage(resultsDir: string): typeof base {
  return base.extend<{ webCoverage: void }, { coverageRecords: CoverageRecords }>({
    coverageRecords: [
      async ({}, use, workerInfo) => {
        const records = new CoverageRecords();
        await use(records);
        const file = path.join(resultsDir, `worker-${workerInfo.workerIndex}.json`);
        fs.writeFileSync(file, JSON.stringify(records), "utf8");
      },
      { scope: "worker" },
    ],
    webCoverage: [
      async ({ browser, javaScriptEnabled, coverageRecords }, use) => {
        const restore = recordContexts(browser, coverageRecords, javaScriptEnabled);
        await use();
        restore();
      },
      { auto: true },
    ],
  });
}

function chooseTest(): typeof base {
  if (process.env.REPORT_WEB_COVERAGE !== "1") return base;
  const resultsDir = process.env.REPORT_WEB_COVERAGE_DIR;
  if (!resultsDir) throw new Error("REPORT_WEB_COVERAGE_DIR must be set (run via `npm run coverage:web`).");
  return withCoverage(resultsDir);
}

export const test = chooseTest();
