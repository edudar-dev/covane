import { expect, test, type Locator, type Page } from "./web-coverage.js";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const BELOW_RAIL_VIEWPORT = { width: 1359, height: 900 };
const SHORT_RAIL_VIEWPORT = { width: 1360, height: 719 };
const PHONE_VIEWPORT = { width: 390, height: 844 };
const SCROLL_OFFSET_PX = 500;
const MIN_SCROLL_OFFSET_PX = 200;
const SUBPIXEL_TOLERANCE_PX = 1;
const SCROLL_TOLERANCE_PX = 2;
const RUN_SNAPSHOTS = process.env.REPORT_SNAPSHOTS === "1";

async function openCleanReport(page: Page): Promise<string[]> {
  const issues: string[] = [];
  const origin = new URL(process.env.REPORT_BASE_URL!).origin;

  page.on("pageerror", (error) => {
    issues.push(`pageerror: ${error.message}`);
  });
  page.on("console", (message) => {
    if (message.type() === "error") {
      issues.push(`console.error: ${message.text()}`);
    }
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

  await page.goto("/index.html", { waitUntil: "networkidle" });
  await page.evaluate(() => document.fonts.ready);
  return issues;
}

async function boxOf(locator: Locator) {
  const box = await locator.boundingBox();
  expect(box, "expected element to have a visible bounding box").not.toBeNull();
  return box!;
}

test.describe("Coverage rail and breakpoints", () => {
  test("has baseline notice and no branch or condition figures", { tag: "@flow:coverage-baseline-notice" }, async ({ page }) => {
    const issues = await openCleanReport(page);
    await expect(page.getByRole("status").filter({ hasText: "Published baseline could not be loaded." })).toBeVisible();
    await expect(page.getByRole("heading", { name: /Branch|Condition/i })).toHaveCount(0);
    expect(issues).toEqual([]);
  });

  test("places summary beside files at 1360x900 with notice above both", { tag: "@flow:coverage-rail-beside-files" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openCleanReport(page);

    const notice = await boxOf(page.getByRole("status").filter({ hasText: "Published baseline could not be loaded." }));
    const summary = await boxOf(page.getByRole("region", { name: "Coverage summary" }));
    const files = await boxOf(page.getByRole("region", { name: "Files" }));

    expect(notice.y + notice.height).toBeLessThanOrEqual(summary.y + SUBPIXEL_TOLERANCE_PX);
    expect(notice.y + notice.height).toBeLessThanOrEqual(files.y + SUBPIXEL_TOLERANCE_PX);
    expect(summary.x + summary.width).toBeLessThanOrEqual(files.x + SUBPIXEL_TOLERANCE_PX);
    expect(summary.y).toBeLessThan(files.y + files.height);
    expect(files.y).toBeLessThan(summary.y + summary.height);
    expect(issues).toEqual([]);
  });

  test("places summary above files at 1359x900", { tag: "@flow:coverage-rail-stacked" }, async ({ page }) => {
    await page.setViewportSize(BELOW_RAIL_VIEWPORT);
    const issues = await openCleanReport(page);

    const notice = await boxOf(page.getByRole("status").filter({ hasText: "Published baseline could not be loaded." }));
    const summary = await boxOf(page.getByRole("region", { name: "Coverage summary" }));
    const counts = await boxOf(page.getByRole("region", { name: "Coverage counts" }));
    const files = await boxOf(page.getByRole("region", { name: "Files" }));

    expect(notice.y + notice.height).toBeLessThanOrEqual(summary.y + SUBPIXEL_TOLERANCE_PX);
    expect(counts.y + counts.height).toBeLessThanOrEqual(files.y + SUBPIXEL_TOLERANCE_PX);
    expect(issues).toEqual([]);
  });

  test("keeps file names and percentages readable without overflow at 390x844", { tag: "@flow:coverage-phone-rows" }, async ({ page }) => {
    await page.setViewportSize(PHONE_VIEWPORT);
    const issues = await openCleanReport(page);

    const overflow = await page.evaluate(() => ({
      scrollWidth: document.documentElement.scrollWidth,
      clientWidth: document.documentElement.clientWidth,
    }));
    expect(overflow.scrollWidth).toBeLessThanOrEqual(overflow.clientWidth);

    const firstFile = page.getByRole("region", { name: "Files" }).getByRole("link", { name: /Item01\.swift/ });
    const fileName = firstFile.getByText("Item01.swift");
    const percent = firstFile.getByText(/%/);
    await expect(fileName).toBeVisible();
    await expect(percent).toBeVisible();
    const nameBox = await boxOf(fileName);
    const percentBox = await boxOf(percent);
    expect(nameBox.x).toBeGreaterThanOrEqual(0);
    expect(nameBox.x + nameBox.width).toBeLessThanOrEqual(percentBox.x + SUBPIXEL_TOLERANCE_PX);
    expect(percentBox.x + percentBox.width).toBeLessThanOrEqual(
      PHONE_VIEWPORT.width + SUBPIXEL_TOLERANCE_PX,
    );
    expect(issues).toEqual([]);
  });

  test("keeps the rail in view after scrolling on a wide tall viewport", { tag: "@flow:coverage-rail-sticky" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openCleanReport(page);

    const summaryLocator = page.getByRole("region", { name: "Coverage summary" });
    const countsLocator = page.getByRole("region", { name: "Coverage counts" });
    const scrolled = await page.evaluate((offset) => {
      window.scrollTo(0, offset);
      return window.scrollY;
    }, SCROLL_OFFSET_PX);
    expect(scrolled).toBeGreaterThan(MIN_SCROLL_OFFSET_PX);

    const summary = await boxOf(summaryLocator);
    const counts = await boxOf(countsLocator);
    expect(summary.y).toBeGreaterThanOrEqual(0);
    expect(counts.y + counts.height).toBeLessThanOrEqual(WIDE_VIEWPORT.height);
    expect(issues).toEqual([]);
  });

  test("lets the rail scroll away on a short viewport", { tag: "@flow:coverage-rail-short-viewport" }, async ({ page }) => {
    await page.setViewportSize(SHORT_RAIL_VIEWPORT);
    const issues = await openCleanReport(page);

    const summaryLocator = page.getByRole("region", { name: "Coverage summary" });
    const before = await boxOf(summaryLocator);
    const scrolled = await page.evaluate((offset) => {
      window.scrollTo(0, offset);
      return window.scrollY;
    }, SCROLL_OFFSET_PX);
    expect(scrolled).toBeGreaterThan(MIN_SCROLL_OFFSET_PX);

    const after = await boxOf(summaryLocator);
    expect(after.y).toBeLessThanOrEqual(before.y - scrolled + SCROLL_TOLERANCE_PX);
    expect(issues).toEqual([]);
  });

  test("matches wide light coverage baseline", { tag: "@flow:coverage-wide-light-pixels" }, async ({ page }) => {
    test.skip(!RUN_SNAPSHOTS, "Pixel baselines run in the pinned Linux container (npm run test:container).");
    await page.emulateMedia({ colorScheme: "light" });
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openCleanReport(page);

    await expect(page).toHaveScreenshot("coverage-wide-light.png", { fullPage: false });
    expect(issues).toEqual([]);
  });

  test("matches phone dark coverage baseline", { tag: "@flow:coverage-phone-dark-pixels" }, async ({ page }) => {
    test.skip(!RUN_SNAPSHOTS, "Pixel baselines run in the pinned Linux container (npm run test:container).");
    await page.emulateMedia({ colorScheme: "dark" });
    await page.setViewportSize(PHONE_VIEWPORT);
    const issues = await openCleanReport(page);

    await expect(page).toHaveScreenshot("coverage-phone-dark.png", { fullPage: false });
    expect(issues).toEqual([]);
  });
});
