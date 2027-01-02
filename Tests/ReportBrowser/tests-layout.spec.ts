import { expect, test, type Locator, type Page } from "./web-coverage.js";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const BELOW_RAIL_VIEWPORT = { width: 1359, height: 900 };
const PHONE_VIEWPORT = { width: 390, height: 844 };
const ROW_WIDE_VIEWPORT = { width: 571, height: 800 };
const ROW_PHONE_VIEWPORT = { width: 570, height: 800 };
const ABOVE_SMALL_PHONE_VIEWPORT = { width: 406, height: 800 };
const SMALL_PHONE_VIEWPORT = { width: 405, height: 800 };
const STICKY_TOP_PX = 24;
const SCROLL_OFFSET_PX = 400;
const MIN_SCROLL_OFFSET_PX = 150;
const SUBPIXEL_TOLERANCE_PX = 1;
const STICKY_TOLERANCE_PX = 4;
const TOUCH_TARGET_PX = 44;
const MIN_TOUCH_INPUT_FONT_PX = 16;
const HERO_MOBILE_FONT_PX = 34;
const HERO_UNIT_RATIO = 0.5;
const RUN_SNAPSHOTS = process.env.REPORT_SNAPSHOTS === "1";

const FAILED_URL = "/_scenarios/tests-failed/tests.html";
const INTERMEDIATE_URL = "/_scenarios/tests-intermediate/tests.html";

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

async function openTestsPage(page: Page, url: string): Promise<string[]> {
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

test.describe("Tests page layout, themes, and failure captures", () => {
  test("wraps long failure output, omits empty details, and toggles rail stickiness by height", { tag: "@flow:tests-failures-rail" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openTestsPage(page, FAILED_URL);

    await expectNoPageOverflow(page);
    const quietFailure = page.getByRole("article").filter({ hasText: "NoDetails · failsQuietly()" });
    await expect(quietFailure).toContainText("Boom without trace");
    await expect(quietFailure.locator("pre")).toHaveCount(0);

    const allSummary = page.getByRole("region", { name: "All groups" });
    const suitesHead = page.getByRole("heading", { name: "Test suites" });
    const summaryBox = await boxOf(allSummary);
    const headBox = await boxOf(suitesHead);
    expect(summaryBox.x + summaryBox.width).toBeLessThanOrEqual(headBox.x + SUBPIXEL_TOLERANCE_PX);
    await expect(allSummary.getByRole("heading", { name: "Slowest tests" })).toBeVisible();

    const scrolled = await page.evaluate((offset) => {
      window.scrollTo(0, offset);
      return window.scrollY;
    }, SCROLL_OFFSET_PX);
    expect(scrolled).toBeGreaterThan(MIN_SCROLL_OFFSET_PX);
    expect(Math.abs((await boxOf(allSummary)).y - STICKY_TOP_PX)).toBeLessThanOrEqual(STICKY_TOLERANCE_PX);

    // Selecting Long-names makes the rail taller than 900px, so it scrolls away with the page.
    await page.evaluate(() => window.scrollTo(0, 0));
    await page.getByRole("button", { name: "Long-names", exact: true }).click();
    const longNamesSummary = page.getByRole("region", { name: "long-names" });
    const tallRailHeight = (await boxOf(longNamesSummary)).height;
    expect(tallRailHeight).toBeGreaterThan(WIDE_VIEWPORT.height - STICKY_TOP_PX);
    await page.evaluate((offset) => window.scrollTo(0, offset), SCROLL_OFFSET_PX);
    await expect.poll(async () => (await boxOf(longNamesSummary)).y).toBeLessThan(0);

    // Below 1360px, summary sits above suites and slowest list is hidden.
    await page.evaluate(() => window.scrollTo(0, 0));
    await page.setViewportSize(BELOW_RAIL_VIEWPORT);
    await page.getByRole("button", { name: "All", exact: true }).click();
    const stackedSummary = await boxOf(page.getByRole("region", { name: "All groups" }));
    const stackedHead = await boxOf(suitesHead);
    expect(stackedSummary.y + stackedSummary.height).toBeLessThanOrEqual(stackedHead.y + SUBPIXEL_TOLERANCE_PX);
    await expect(page.getByRole("heading", { name: "Slowest tests" })).toBeHidden();
    expect(issues).toEqual([]);
  });

  for (const scheme of ["light", "dark"] as const) {
    for (const [label, viewport] of [
      ["wide", WIDE_VIEWPORT],
      ["phone", PHONE_VIEWPORT],
    ] as const) {
      test(`renders cleanly in ${scheme} theme at ${label} width`, { tag: "@flow:tests-theme-layout" }, async ({ page }) => {
        await page.emulateMedia({ colorScheme: scheme });
        await page.setViewportSize(viewport);
        const issues = await openTestsPage(page, FAILED_URL);

        await expectNoPageOverflow(page);
        const failureBox = await boxOf(page.getByRole("article").filter({ hasText: "Alpha.Core.Parser · rejectsEmpty()" }));
        expect(failureBox.x).toBeGreaterThanOrEqual(0);
        expect(failureBox.x + failureBox.width).toBeLessThanOrEqual(viewport.width + SUBPIXEL_TOLERANCE_PX);

        const allTabBox = await boxOf(page.getByRole("button", { name: "All", exact: true }));
        expect(allTabBox.height).toBeGreaterThanOrEqual(TOUCH_TARGET_PX);
        expect(allTabBox.width).toBeGreaterThanOrEqual(TOUCH_TARGET_PX);
        expect(issues).toEqual([]);
      });
    }
  }

  test("orders time before name at 571px and aligns time right at 570px", { tag: "@flow:tests-row-order" }, async ({ page }) => {
    const positionsOf = (row: Locator) =>
      row.evaluate((el) => {
        const time = el.querySelector(".time")!.getBoundingClientRect();
        const range = document.createRange();
        const textNode = [...el.childNodes].find((n) => n.nodeType === Node.TEXT_NODE && n.textContent?.trim());
        range.selectNodeContents(textNode!);
        return { timeX: time.x, nameX: range.getBoundingClientRect().x };
      });
    await page.setViewportSize(ROW_WIDE_VIEWPORT);
    const issues = await openTestsPage(page, FAILED_URL);
    const row = page.locator("details li", { hasText: "parsesValid()" });
    const widePositions = await positionsOf(row);
    expect(widePositions.timeX).toBeLessThan(widePositions.nameX);

    await page.setViewportSize(ROW_PHONE_VIEWPORT);
    const phonePositions = await positionsOf(row);
    expect(phonePositions.timeX).toBeGreaterThan(phonePositions.nameX);
    expect(issues).toEqual([]);
  });

  for (const scheme of ["light", "dark"] as const) {
    test(`matches failure block baseline (${scheme})`, { tag: "@flow:tests-failure-pixels" }, async ({ page }) => {
      test.skip(!RUN_SNAPSHOTS, "Pixel baselines run in the pinned Linux container (npm run test:container).");
      await page.emulateMedia({ colorScheme: scheme });
      await page.setViewportSize(WIDE_VIEWPORT);
      const issues = await openTestsPage(page, FAILED_URL);

      const failure = page.getByRole("article").filter({ hasText: "Alpha.Core.Parser · rejectsEmpty()" });
      await expect(failure).toHaveScreenshot(`failure-block-wide-${scheme}.png`, { animations: "disabled" });
      expect(issues).toEqual([]);
    });
  }

  test("keeps an intermediate package visible for a direct failing case while hiding its passing child suite", { tag: "@flow:tests-filter-nested" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openTestsPage(page, INTERMEDIATE_URL);

    const folder = (name: RegExp) =>
      page.locator("details", { has: page.locator(":scope > summary", { hasText: name }) });
    const topPkg = folder(/^ExampleTests\b/);
    const parentPkg = folder(/^Parent\b/);
    const childSuite = folder(/^Child\b/);
    const failingRow = page.locator("details li", { hasText: "failingCase()" });
    const passingRow = page.locator("details li", { hasText: "passingCase()" });
    const search = page.getByRole("searchbox", { name: "Filter tests" });
    const failedOnly = page.getByRole("checkbox", { name: "Failed only" });

    // Collapse ancestors so filtering must reopen them, not rely on initial open state.
    await parentPkg.locator(":scope > summary").click();
    await topPkg.locator(":scope > summary").click();
    await expect(topPkg).not.toHaveAttribute("open", "");
    await expect(parentPkg).not.toHaveAttribute("open", "");

    await search.fill("failingCase");
    await expect(topPkg).toBeVisible();
    await expect(topPkg).toHaveAttribute("open", "");
    await expect(parentPkg).toBeVisible();
    await expect(parentPkg).toHaveAttribute("open", "");
    await expect(failingRow).toBeVisible();
    await expect(childSuite).toBeHidden();
    await expect(passingRow).toBeHidden();

    await search.fill("");
    await parentPkg.locator(":scope > summary").click();
    await topPkg.locator(":scope > summary").click();
    await failedOnly.check();
    await expect(topPkg).toBeVisible();
    await expect(topPkg).toHaveAttribute("open", "");
    await expect(parentPkg).toBeVisible();
    await expect(parentPkg).toHaveAttribute("open", "");
    await expect(failingRow).toBeVisible();
    await expect(childSuite).toBeHidden();
    await expect(passingRow).toBeHidden();
    expect(issues).toEqual([]);
  });

  test("wraps controls without overflow and expands search to a full row at 570 px and below", { tag: "@flow:tests-controls-wrap" }, async ({ page }) => {
    const issues = await openTestsPage(page, FAILED_URL);
    const head = page.locator(".test-suites-head");
    const filters = page.locator(".test-filters");
    const failedOnly = page.locator(".failed-only");
    const search = page.locator(".test-search");

    for (const viewport of [ROW_PHONE_VIEWPORT, PHONE_VIEWPORT]) {
      await page.setViewportSize(viewport);
      await expectNoPageOverflow(page);
      expect(
        await head.evaluate((el) => el.scrollWidth <= el.clientWidth),
        `controls head fits at ${viewport.width}px`,
      ).toBe(true);

      const filtersBox = await boxOf(filters);
      const failedOnlyBox = await boxOf(failedOnly);
      const searchBox = await boxOf(search);
      expect(searchBox.y, `search wraps below Failed only at ${viewport.width}px`).toBeGreaterThanOrEqual(
        failedOnlyBox.y + failedOnlyBox.height - SUBPIXEL_TOLERANCE_PX,
      );
      expect(
        Math.abs(searchBox.width - filtersBox.width),
        `search takes a full row at ${viewport.width}px`,
      ).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX);
    }
    expect(issues).toEqual([]);
  });

  test("scales summary figures, keeps units at half size, and wraps totals and changes at 405 px and below", { tag: "@flow:tests-hero-scale" }, async ({ page }) => {
    await page.setViewportSize(ABOVE_SMALL_PHONE_VIEWPORT);
    const issues = await openTestsPage(page, FAILED_URL);
    const summary = page.getByRole("region", { name: "All groups" });
    const figures = summary.locator(".test-figure");
    expect(await figures.count()).toBeGreaterThanOrEqual(2);

    const widerFontSize = await figures.first().evaluate((el) => parseFloat(getComputedStyle(el).fontSize));
    expect(widerFontSize).toBeGreaterThan(HERO_MOBILE_FONT_PX);

    await page.setViewportSize(SMALL_PHONE_VIEWPORT);
    await expectNoPageOverflow(page);

    for (const figure of await figures.all()) {
      const metrics = await figure.evaluate((el) => {
        const style = getComputedStyle(el);
        const unit = el.querySelector("span");
        const article = el.closest("article")!;
        return {
          fontSize: parseFloat(style.fontSize),
          unitFontSize: unit ? parseFloat(getComputedStyle(unit).fontSize) : null,
          overflowWrap: style.overflowWrap,
          fitsWidth: el.getBoundingClientRect().right <= article.getBoundingClientRect().right + 1,
        };
      });
      expect(metrics.fontSize).toBeLessThanOrEqual(HERO_MOBILE_FONT_PX + SUBPIXEL_TOLERANCE_PX);
      expect(metrics.fontSize).toBeLessThan(widerFontSize);
      expect(metrics.unitFontSize).not.toBeNull();
      expect(Math.abs(metrics.unitFontSize! - metrics.fontSize * HERO_UNIT_RATIO)).toBeLessThanOrEqual(
        SUBPIXEL_TOLERANCE_PX,
      );
      expect(metrics.overflowWrap).toBe("anywhere");
      expect(metrics.fitsWidth).toBe(true);
    }

    const details = await summary.locator(":scope > article .test-detail").all();
    expect(details.length).toBeGreaterThan(0);
    for (const detail of details) {
      const detailMetrics = await detail.evaluate((el) => {
        const article = el.closest("article")!;
        return {
          overflowWrap: getComputedStyle(el).overflowWrap,
          fitsWidth: el.getBoundingClientRect().right <= article.getBoundingClientRect().right + 1,
        };
      });
      expect(detailMetrics.overflowWrap).toBe("anywhere");
      expect(detailMetrics.fitsWidth).toBe(true);
    }
    expect(issues).toEqual([]);
  });
});

test.describe("Tests coarse pointer touch targets", () => {
  test.use({ hasTouch: true, isMobile: true, viewport: PHONE_VIEWPORT });

  test("gives every Tests control and summary row at least 44 px touch targets", { tag: "@flow:tests-touch-targets" }, async ({ page }) => {
    const expectTouchTarget = async (locator: Locator, label: string) => {
      const box = await boxOf(locator);
      expect(box.width, `${label} width`).toBeGreaterThanOrEqual(TOUCH_TARGET_PX);
      expect(box.height, `${label} height`).toBeGreaterThanOrEqual(TOUCH_TARGET_PX);
    };

    const issues = await openTestsPage(page, FAILED_URL);
    expect(await page.evaluate(() => matchMedia("(pointer: coarse)").matches)).toBe(true);

    const groupTabs = await page.locator(".test-groups button").all();
    expect(groupTabs.length).toBeGreaterThan(1);
    for (const tab of groupTabs) {
      const name = (await tab.innerText()).trim();
      await expectTouchTarget(tab, `Tests group tab "${name}"`);
    }

    await expectTouchTarget(page.locator(".failed-only"), "Tests Failed only");

    const search = page.locator("#test-search");
    await expectTouchTarget(search, "Tests search");
    const searchFontSize = await search.evaluate((el) => parseFloat(getComputedStyle(el).fontSize));
    expect(searchFontSize).toBeGreaterThanOrEqual(MIN_TOUCH_INPUT_FONT_PX);

    // Open every package so every nested package and suite summary is visible and measured.
    await page.locator("details.package").evaluateAll((elements) => {
      for (const el of elements) {
        (el as HTMLDetailsElement).open = true;
      }
    });

    const packageSummaries = await page.locator("details.package > summary").all();
    expect(packageSummaries.length).toBeGreaterThan(0);
    for (const summary of packageSummaries) {
      const name = (await summary.innerText()).trim();
      await expectTouchTarget(summary, `Tests package summary "${name}"`);
    }

    const suiteSummaries = await page.locator("details.suite > summary").all();
    expect(suiteSummaries.length).toBeGreaterThan(0);
    for (const summary of suiteSummaries) {
      const name = (await summary.innerText()).trim();
      await expectTouchTarget(summary, `Tests suite summary "${name}"`);
    }

    expect(issues).toEqual([]);
  });
});
