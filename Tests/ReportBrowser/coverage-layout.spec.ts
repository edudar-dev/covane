import { expect, test, type Locator, type Page } from "./web-coverage.js";

const LINES_ONLY_URL = "/index.html";
const LINES_REGIONS_URL = "/_scenarios/coverage-lines-regions/index.html";
const BRANCHES_URL = "/_scenarios/linked/tests/2222222/index.html";

const WIDE_VIEWPORT = { width: 1600, height: 900 };
const DESKTOP_VIEWPORT = { width: 1360, height: 900 };
const BREAKPOINT_HEIGHT = 800;
const SCROLL_OFFSET_PX = 500;
const MIN_SCROLL_OFFSET_PX = 200;
const SUBPIXEL_TOLERANCE_PX = 1;
const BAR_PERCENT_TOLERANCE = 1;
const TRACK_RATIO_TOLERANCE = 0.02;
const FULL_BAR_RATIO = 1;
const EXTRA_COLUMNS_BAR_RATIO = 2 / 3;
const COLUMN_ORDER = ["bar", "missed", "change", "regionsMissed", "regionsChange", "branches", "conditions"] as const;
type OptionalColumn = (typeof COLUMN_ORDER)[number];

const COLUMN_SELECTORS: Record<OptionalColumn, string> = {
  bar: ".bar",
  missed: '[data-sort="missed"]',
  change: ".change",
  regionsMissed: ".regions-missed",
  regionsChange: ".regions-change",
  branches: ".branches",
  conditions: ".conditions",
};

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

async function openPage(page: Page, url: string): Promise<string[]> {
  const issues = trackPageIssues(page);
  await page.goto(url, { waitUntil: "networkidle" });
  await page.evaluate(() => document.fonts.ready);
  return issues;
}

async function boxOf(locator: Locator) {
  const box = await locator.boundingBox();
  expect(box, "expected element to have a visible bounding box").not.toBeNull();
  return box!;
}

async function expectNoPageOverflow(page: Page) {
  const overflow = await page.evaluate(() => ({
    scrollWidth: document.documentElement.scrollWidth,
    clientWidth: document.documentElement.clientWidth,
  }));
  expect(overflow.scrollWidth).toBeLessThanOrEqual(overflow.clientWidth);
}

async function expectHeaderMatchesRows(page: Page) {
  const layout = await page.evaluate(() => {
    const header = document.querySelector(".row.columns")!;
    const moduleRow = document.querySelector("details.module > summary.row")!;
    const fileRow = document.querySelector("details.module[open] > a.row.file")!;
    const describe = (row: Element) => ({
      tracks: getComputedStyle(row).gridTemplateColumns.split(" ").map(parseFloat),
      visibleCells: [...row.children].filter((child) => getComputedStyle(child).display !== "none").length,
    });
    return { header: describe(header), module: describe(moduleRow), file: describe(fileRow) };
  });
  expect(layout.header.visibleCells).toBe(layout.header.tracks.length);
  expect(layout.module.visibleCells).toBe(layout.header.visibleCells);
  expect(layout.file.visibleCells).toBe(layout.header.visibleCells);
  expect(layout.module.tracks.length).toBe(layout.header.tracks.length);
  expect(layout.file.tracks.length).toBe(layout.header.tracks.length);
  layout.header.tracks.forEach((width, index) => {
    expect(Math.abs(layout.module.tracks[index] - width)).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX);
    expect(Math.abs(layout.file.tracks[index] - width)).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX);
  });
}

async function expectColumnVisibility(page: Page, width: number, expected: Partial<Record<OptionalColumn, boolean>>) {
  await page.setViewportSize({ width, height: BREAKPOINT_HEIGHT });
  await expectNoPageOverflow(page);
  await expectHeaderMatchesRows(page);
  const header = page.locator(".row.columns");
  for (const column of COLUMN_ORDER) {
    const shouldShow = expected[column];
    if (shouldShow === undefined) continue;
    const selector = COLUMN_SELECTORS[column];
    const headerCell = header.locator(selector).first();
    if (shouldShow) {
      await expect(headerCell, `${column} heading at ${width}px`).toBeVisible();
    } else {
      await expect(headerCell, `${column} heading at ${width}px`).toBeHidden();
    }
  }
}

async function barToNameTrackRatio(page: Page, url: string): Promise<number> {
  await page.setViewportSize(WIDE_VIEWPORT);
  const issues = await openPage(page, url);
  const ratio = await page.evaluate(() => {
    const tracks = getComputedStyle(document.querySelector(".row.columns")!).gridTemplateColumns.split(" ").map(parseFloat);
    return tracks[1] / tracks[0];
  });
  expect(issues).toEqual([]);
  return ratio;
}

test.describe("Coverage layout, columns, and styling", () => {
  test("hides line and region columns in stages at 810, 710, and 570 px", { tag: "@flow:coverage-columns-lines-regions" }, async ({ page }) => {
    const issues = await openPage(page, LINES_REGIONS_URL);
    await expectColumnVisibility(page, 811, { bar: true, missed: true, change: true, regionsMissed: true, regionsChange: true });
    await expectColumnVisibility(page, 810, { bar: false, missed: true, change: true, regionsMissed: true, regionsChange: true });
    await expectColumnVisibility(page, 711, { bar: false, missed: true, change: true, regionsMissed: true, regionsChange: true });
    await expectColumnVisibility(page, 710, { bar: false, missed: false, change: true, regionsMissed: false, regionsChange: true });
    await expectColumnVisibility(page, 571, { bar: false, missed: false, change: true, regionsMissed: false, regionsChange: true });
    await expectColumnVisibility(page, 570, { bar: false, missed: false, change: false, regionsMissed: false, regionsChange: false });
    expect(issues).toEqual([]);
  });

  test("hides columns around the rail with branch and condition metrics", { tag: "@flow:coverage-columns-branches" }, async ({ page }) => {
    const issues = await openPage(page, BRANCHES_URL);
    await expectColumnVisibility(page, 1600, { bar: true, missed: true, change: true, regionsMissed: true, regionsChange: true, branches: true, conditions: true });
    await expectColumnVisibility(page, 1599, { bar: false, missed: true, change: true, regionsMissed: true, regionsChange: true, branches: true, conditions: true });
    await expectColumnVisibility(page, 1360, { bar: false, missed: true, change: true, regionsMissed: true, regionsChange: true, branches: true, conditions: true });
    await expectColumnVisibility(page, 1359, { bar: true, missed: true, change: true, regionsMissed: true, regionsChange: true, branches: true, conditions: true });
    await expectColumnVisibility(page, 1041, { bar: true, missed: true, change: true, regionsMissed: true, regionsChange: true, branches: true, conditions: true });
    await expectColumnVisibility(page, 1040, { bar: false, missed: true, change: true, regionsMissed: true, regionsChange: true, branches: true, conditions: true });
    await expectColumnVisibility(page, 901, { bar: false, missed: true, change: true, regionsMissed: true, regionsChange: true, branches: true, conditions: true });
    await expectColumnVisibility(page, 900, { bar: false, missed: false, change: true, regionsMissed: false, regionsChange: true, branches: true, conditions: true });
    await expectColumnVisibility(page, 711, { bar: false, missed: false, change: true, regionsMissed: false, regionsChange: true, branches: true, conditions: true });
    await expectColumnVisibility(page, 710, { bar: false, missed: false, change: false, regionsMissed: false, regionsChange: false, branches: true, conditions: true });
    await expectColumnVisibility(page, 571, { bar: false, missed: false, change: false, regionsMissed: false, regionsChange: false, branches: true, conditions: true });
    await expectColumnVisibility(page, 570, { bar: false, missed: false, change: false, regionsMissed: false, regionsChange: false, branches: false, conditions: false });
    expect(issues).toEqual([]);
  });

  test("omits region figures and columns for lines-only reports and draws line share bars", { tag: "@flow:coverage-lines-only" }, async ({ page }) => {
    const issues = await openPage(page, LINES_ONLY_URL);
    await expect(page.getByRole("heading", { name: "Region coverage" })).toHaveCount(0);
    await expect(page.locator(".regions, .regions-missed, .regions-change")).toHaveCount(0);
    await expect(page.getByRole("button", { name: "Overall" })).toHaveCount(0);

    const barChecks = await page.evaluate(() =>
      [...document.querySelectorAll("details.module[open] > a.row.file")].map((row) => ({
        title: row.querySelector(".bar")?.getAttribute("title"),
        fillWidth: parseFloat((row.querySelector(".fill") as HTMLElement).style.width),
        linePercent: parseFloat((row as HTMLElement).dataset.percent ?? "NaN"),
      })),
    );
    expect(barChecks.length).toBeGreaterThan(0);
    for (const check of barChecks) {
      expect(check.title).toBeNull();
      expect(Math.abs(check.fillWidth - check.linePercent)).toBeLessThanOrEqual(BAR_PERCENT_TOLERANCE);
    }

    for (const width of [1600, 1360, 810, 710, 570, 390]) {
      await page.setViewportSize({ width, height: BREAKPOINT_HEIGHT });
      await expectNoPageOverflow(page);
      await expectHeaderMatchesRows(page);
    }
    expect(issues).toEqual([]);
  });

  test("moves sparklines below figures while keeping metrics side by side at 570 px", { tag: "@flow:coverage-hero-narrow" }, async ({ page }) => {
    const issues = await openPage(page, BRANCHES_URL);
    await page.setViewportSize({ width: 571, height: BREAKPOINT_HEIGHT });
    for (const metric of await page.locator(".metrics:not(.secondary) .metric").all()) {
      const value = await boxOf(metric.locator(".value"));
      const chart = await boxOf(metric.locator("svg"));
      expect(chart.x).toBeGreaterThanOrEqual(value.x + value.width - SUBPIXEL_TOLERANCE_PX);
    }

    await page.setViewportSize({ width: 570, height: BREAKPOINT_HEIGHT });
    await expectNoPageOverflow(page);
    const metrics = page.locator(".metrics:not(.secondary) .metric");
    const first = await boxOf(metrics.nth(0));
    const second = await boxOf(metrics.nth(1));
    expect(second.x).toBeGreaterThanOrEqual(first.x + first.width - SUBPIXEL_TOLERANCE_PX);
    expect(first.y).toBeLessThan(second.y + second.height);
    expect(second.y).toBeLessThan(first.y + first.height);
    for (const metric of await metrics.all()) {
      const value = await boxOf(metric.locator(".value"));
      const chart = await boxOf(metric.locator("svg"));
      expect(chart.y).toBeGreaterThanOrEqual(value.y + value.height - SUBPIXEL_TOLERANCE_PX);
    }
    for (const count of await page.locator(".strip .count").all()) {
      const value = await boxOf(count.locator(".value"));
      const label = await boxOf(count.locator("h2"));
      const valueCenter = value.x + value.width / 2;
      const labelCenter = label.x + label.width / 2;
      expect(label.y).toBeGreaterThanOrEqual(value.y + value.height - SUBPIXEL_TOLERANCE_PX);
      expect(Math.abs(labelCenter - valueCenter)).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX * 2);
    }
    expect(issues).toEqual([]);
  });

  test("sorts siblings by Overall mean in each direction", { tag: "@flow:coverage-sort-overall" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openPage(page, LINES_REGIONS_URL);
    const files = page.getByRole("region", { name: "Files" });
    const overallBtn = files.getByRole("button", { name: "Overall" });
    const rootList = files.locator(".modules");
    const readSiblings = () =>
      rootList.evaluate((el) =>
        [...el.children].map((child) => ({
          name: (child as HTMLElement).dataset.name ?? "",
          overall: parseFloat((child as HTMLElement).dataset.overall ?? "NaN"),
        })),
      );

    await overallBtn.click();
    await expect(overallBtn).toHaveAttribute("data-direction", "ascending");
    const asc = await readSiblings();
    expect(asc.map((row) => row.name)).toEqual(["Beta", "Root.swift", "Zebra", "apple"]);
    expect(asc[0].overall).toBeLessThan(asc[1].overall);
    expect(asc[1].overall).toBeLessThan(asc[2].overall);
    expect(asc[2].overall).toBeLessThan(asc[3].overall);

    await overallBtn.click();
    await expect(overallBtn).toHaveAttribute("data-direction", "descending");
    const desc = await readSiblings();
    expect(desc.map((row) => row.name)).toEqual(["apple", "Zebra", "Root.swift", "Beta"]);
    expect(issues).toEqual([]);
  });

  test("keeps column headings sticky while module and file rows scroll underneath", { tag: "@flow:coverage-sticky-headings" }, async ({ page }) => {
    await page.setViewportSize(DESKTOP_VIEWPORT);
    const issues = await openPage(page, LINES_ONLY_URL);
    const columns = page.locator(".row.columns");
    const scrolled = await page.evaluate((offset) => {
      window.scrollTo(0, offset);
      return window.scrollY;
    }, SCROLL_OFFSET_PX);
    expect(scrolled).toBeGreaterThan(MIN_SCROLL_OFFSET_PX);

    const headerBox = await boxOf(columns);
    expect(headerBox.y).toBeGreaterThanOrEqual(-SUBPIXEL_TOLERANCE_PX);
    expect(headerBox.y).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX);
    const onTop = await page.evaluate(({ x, y }) => {
      const hit = document.elementFromPoint(x, y);
      return Boolean(hit?.closest(".row.columns"));
    }, { x: headerBox.x + headerBox.width / 2, y: headerBox.y + headerBox.height / 2 });
    expect(onTop).toBe(true);
    const firstRowBox = await boxOf(page.locator("details.module[open] > a.row.file").first());
    expect(firstRowBox.y).toBeLessThan(headerBox.y + headerBox.height);
    expect(issues).toEqual([]);
  });

  test("keeps tier colours off rows while highlighting hovered rows and underlining names", { tag: "@flow:coverage-row-styling" }, async ({ page }) => {
    await page.setViewportSize(DESKTOP_VIEWPORT);
    const issues = await openPage(page, LINES_ONLY_URL);
    const rows = page.locator("details.module[open] > a.row.file");
    const styleSamples = await rows.evaluateAll((elements) => {
      const styles = elements.slice(0, 6).map((el) => ({
        tier: el.querySelector(".percent")?.className ?? "",
        rowColor: getComputedStyle(el).color,
        rowBg: getComputedStyle(el).backgroundColor,
        percentColor: getComputedStyle(el.querySelector(".percent")!).color,
      }));
      return styles;
    });
    const tiers = new Set(styleSamples.map((sample) => sample.tier));
    expect(tiers.size).toBe(3);
    expect(new Set(styleSamples.map((sample) => sample.rowColor)).size).toBe(1);
    expect(new Set(styleSamples.map((sample) => sample.rowBg)).size).toBe(1);
    expect(new Set(styleSamples.map((sample) => sample.percentColor)).size).toBe(3);

    const target = rows.first();
    const beforeBg = await target.evaluate((el) => getComputedStyle(el).backgroundColor);
    await target.hover();
    const afterHover = await target.evaluate((el) => ({
      bg: getComputedStyle(el).backgroundColor,
      decoration: getComputedStyle(el.querySelector(".name")!).textDecorationLine,
    }));
    expect(afterHover.bg).not.toBe(beforeBg);
    expect(afterHover.decoration).toContain("underline");
    expect(issues).toEqual([]);
  });

  test("gives bars equal width to names or two-thirds beside extra columns on wide tables", { tag: "@flow:coverage-bar-width" }, async ({ page }) => {
    const linesOnlyRatio = await barToNameTrackRatio(page, LINES_ONLY_URL);
    const linesRegionsRatio = await barToNameTrackRatio(page, LINES_REGIONS_URL);
    const branchesRatio = await barToNameTrackRatio(page, BRANCHES_URL);
    expect(Math.abs(linesOnlyRatio - FULL_BAR_RATIO)).toBeLessThanOrEqual(TRACK_RATIO_TOLERANCE);
    expect(Math.abs(linesRegionsRatio - EXTRA_COLUMNS_BAR_RATIO)).toBeLessThanOrEqual(TRACK_RATIO_TOLERANCE);
    expect(Math.abs(branchesRatio - EXTRA_COLUMNS_BAR_RATIO)).toBeLessThanOrEqual(TRACK_RATIO_TOLERANCE);
  });
});
