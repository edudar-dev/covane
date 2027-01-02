import { expect, test, type Page } from "./web-coverage.js";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const ROLES_INDEX_URL = "/_scenarios/roles-report/index.html";
const ROLES_SOURCE_URL = "/_scenarios/roles-report/coverage/Medium/Partly.swift.html";
const ROLES_TESTS_URL = "/_scenarios/roles-report/tests.html";
const ROLES_HISTORY_URL = "/_scenarios/history-series-roles/index.html";
const SCHEMES = ["light", "dark"] as const;
const SERIES_NAMES = ["lines", "regions", "branches", "conditions"] as const;
const MISSED_TINT_PERCENT = 12;
const UNRUN_TINT_PERCENT = 24;

const ROLE_COLOURS = {
  light: {
    high: "rgb(11, 107, 80)", partial: "rgb(138, 82, 0)", low: "rgb(161, 29, 47)",
    lowHex: "#a11d2f", defaultLowHex: "#ad4137",
    increase: "rgb(27, 110, 34)", decrease: "rgb(158, 28, 107)",
    lines: "rgb(44, 79, 184)", regions: "rgb(181, 56, 122)",
    branches: "rgb(10, 124, 102)", conditions: "rgb(92, 70, 16)",
  },
  dark: {
    high: "rgb(92, 224, 176)", partial: "rgb(240, 192, 80)", low: "rgb(255, 143, 143)",
    lowHex: "#ff8f8f", defaultLowHex: "#ff9b8c",
    increase: "rgb(126, 232, 126)", decrease: "rgb(255, 126, 182)",
    lines: "rgb(127, 166, 255)", regions: "rgb(245, 140, 210)",
    branches: "rgb(92, 230, 208)", conditions: "rgb(230, 210, 138)",
  },
} as const;

function trackPageIssues(page: Page): string[] {
  const issues: string[] = [];
  const origin = new URL(process.env.REPORT_BASE_URL!).origin;
  page.on("pageerror", (error) => issues.push(`pageerror: ${error.message}`));
  page.on("console", (message) => {
    if (message.type() === "error") issues.push(`console.error: ${message.text()}`);
  });
  page.on("requestfailed", (request) => {
    if (request.url().startsWith(origin)) {
      issues.push(`requestfailed: ${request.url()} (${request.failure()?.errorText ?? "unknown"})`);
    }
  });
  page.on("response", (response) => {
    if (response.url().startsWith(origin) && response.status() >= 400) {
      issues.push(`http ${response.status()}: ${response.url()}`);
    }
  });
  return issues;
}

async function openPage(page: Page, url: string) {
  await page.goto(url, { waitUntil: "networkidle" });
  await page.evaluate(() => document.fonts.ready);
}

test.describe("Project role colours", () => {
  test("applies project tier colours to figures, bars, source tints, and Tests marks in both themes", { tag: "@flow:shared-tier-role-colours" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = trackPageIssues(page);

    await openPage(page, ROLES_INDEX_URL);
    for (const scheme of SCHEMES) {
      await page.emulateMedia({ colorScheme: scheme });
      const expected = ROLE_COLOURS[scheme];
      const styles = await page.evaluate(() => ({
        highFigure: getComputedStyle(document.querySelector(".percent.high")!).color,
        partialFigure: getComputedStyle(document.querySelector(".percent.medium")!).color,
        lowFigure: getComputedStyle(document.querySelector(".percent.low")!).color,
        highBar: getComputedStyle(document.querySelector(".fill.high")!).backgroundColor,
        partialBar: getComputedStyle(document.querySelector(".fill.medium")!).backgroundColor,
        lowBar: getComputedStyle(document.querySelector(".fill.low")!).backgroundColor,
      }));
      expect(styles, `Coverage figures and bars in ${scheme}`).toEqual({
        highFigure: expected.high, partialFigure: expected.partial, lowFigure: expected.low,
        highBar: expected.high, partialBar: expected.partial, lowBar: expected.low,
      });
    }

    await openPage(page, ROLES_SOURCE_URL);
    for (const scheme of SCHEMES) {
      await page.emulateMedia({ colorScheme: scheme });
      const expected = ROLE_COLOURS[scheme];
      const tints = await page.evaluate(({ lowHex, defaultLowHex, missedPct, unrunPct }) => {
        const resolve = (prop: "backgroundImage" | "backgroundColor", value: string) => {
          const probe = document.createElement("div");
          probe.style[prop] = value;
          document.body.append(probe);
          const computed = getComputedStyle(probe)[prop];
          probe.remove();
          return computed;
        };
        const missedMix = `color-mix(in oklab, ${lowHex} ${missedPct}%, transparent)`;
        const defaultMissedMix = `color-mix(in oklab, ${defaultLowHex} ${missedPct}%, transparent)`;
        return {
          missedActual: getComputedStyle(document.querySelector(".source tr.missed td.code")!).backgroundImage,
          missedExpected: resolve("backgroundImage", `linear-gradient(${missedMix}, ${missedMix})`),
          missedDefault: resolve("backgroundImage", `linear-gradient(${defaultMissedMix}, ${defaultMissedMix})`),
          unrunActual: getComputedStyle(document.querySelector(".source .unrun")!).backgroundColor,
          unrunExpected: resolve("backgroundColor", `color-mix(in oklab, ${lowHex} ${unrunPct}%, transparent)`),
          unrunDefault: resolve("backgroundColor", `color-mix(in oklab, ${defaultLowHex} ${unrunPct}%, transparent)`),
        };
      }, { lowHex: expected.lowHex, defaultLowHex: expected.defaultLowHex, missedPct: MISSED_TINT_PERCENT, unrunPct: UNRUN_TINT_PERCENT });
      expect(tints.missedActual, `missed line tint in ${scheme}`).toBe(tints.missedExpected);
      expect(tints.missedActual, `missed line tint differs from default in ${scheme}`).not.toBe(tints.missedDefault);
      expect(tints.unrunActual, `unrun span tint in ${scheme}`).toBe(tints.unrunExpected);
      expect(tints.unrunActual, `unrun span tint differs from default in ${scheme}`).not.toBe(tints.unrunDefault);
    }

    await openPage(page, ROLES_TESTS_URL);
    for (const scheme of SCHEMES) {
      await page.emulateMedia({ colorScheme: scheme });
      const expected = ROLE_COLOURS[scheme];
      const marks = await page.evaluate(() => ({
        passed: getComputedStyle(document.querySelector(".suite li.passed")!, "::before").color,
        failed: getComputedStyle(document.querySelector(".suite li.failed")!, "::before").color,
      }));
      expect(marks, `Tests pass/fail marks in ${scheme}`).toEqual({ passed: expected.high, failed: expected.low });
    }
    expect(issues).toEqual([]);
  });

  test("applies project increase and decrease colours to favourable and unfavourable changes in both themes", { tag: "@flow:shared-change-role-colours" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = trackPageIssues(page);

    await openPage(page, ROLES_INDEX_URL);
    for (const scheme of SCHEMES) {
      await page.emulateMedia({ colorScheme: scheme });
      const expected = ROLE_COLOURS[scheme];
      const changes = await page.evaluate(() => ({
        up: getComputedStyle(document.querySelector(".change.up")!).color,
        down: getComputedStyle(document.querySelector(".change.down")!).color,
      }));
      expect(changes.up, `favourable change in ${scheme}`).toBe(expected.increase);
      expect(changes.up, `favourable change distinct from high tier in ${scheme}`).not.toBe(expected.high);
      expect(changes.down, `unfavourable change in ${scheme}`).toBe(expected.decrease);
      expect(changes.down, `unfavourable change distinct from low tier in ${scheme}`).not.toBe(expected.low);
    }
    expect(issues).toEqual([]);
  });

  test("applies project series colours to the History chart, legend, and Coverage sparklines in both themes", { tag: "@flow:shared-series-role-colours" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = trackPageIssues(page);

    await openPage(page, ROLES_HISTORY_URL);
    for (const scheme of SCHEMES) {
      await page.emulateMedia({ colorScheme: scheme });
      const expected = ROLE_COLOURS[scheme];
      const historyColours = await page.evaluate((seriesNames) =>
        Object.fromEntries(seriesNames.map((name) => [name, {
          stroke: getComputedStyle(document.querySelector(`.history-chart path.trend-line.trend-${name}`)!).stroke,
          swatch: getComputedStyle(document.querySelector(`.trend-legend .trend-${name}-swatch`)!).backgroundColor,
        }])),
        SERIES_NAMES,
      );
      for (const name of SERIES_NAMES) {
        expect(historyColours[name], `History ${name} series in ${scheme}`).toEqual({ stroke: expected[name], swatch: expected[name] });
      }
    }

    await openPage(page, ROLES_INDEX_URL);
    for (const scheme of SCHEMES) {
      await page.emulateMedia({ colorScheme: scheme });
      const expected = ROLE_COLOURS[scheme];
      const sparklines = await page.evaluate(() => ({
        lines: getComputedStyle(document.querySelector(".metric .coverage-trend path.trend-line.trend-lines")!).stroke,
        regions: getComputedStyle(document.querySelector(".metric .coverage-trend path.trend-line.trend-regions")!).stroke,
      }));
      expect(sparklines, `Coverage sparklines in ${scheme}`).toEqual({ lines: expected.lines, regions: expected.regions });
    }
    expect(issues).toEqual([]);
  });
});
