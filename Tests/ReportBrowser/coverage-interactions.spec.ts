import { expect, test, type Locator, type Page } from "./web-coverage.js";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const STICKY_THRESHOLD_VIEWPORT = { width: 1360, height: 720 };
const FULL_BAR_VIEWPORT = { width: 1600, height: 900 };
const PHONE_VIEWPORT = { width: 390, height: 844 };
const BREAKPOINT_NO_LEGEND = { width: 710, height: 800 };
const BREAKPOINT_PHONE = { width: 570, height: 800 };
const MIN_TOUCH_INPUT_FONT_PX = 16;
const FINE_INPUT_FONT_PX = 14;
const SCROLL_OFFSET_PX = 400;
const MIN_SCROLL_OFFSET_PX = 100;
const SUBPIXEL_TOLERANCE_PX = 1;
const SCROLL_TOLERANCE_PX = 2;

const EARLIER_URL = "/_scenarios/linked/tests/1111111/index.html";
const LATEST_URL = "/_scenarios/linked/tests/2222222/index.html";
const THEMED_URL = "/_scenarios/coverage-themed/index.html";
const INCOMPLETE_URL = "/_scenarios/coverage-incomplete/index.html";
const INCOMPLETE_NO_TESTS_URL = "/_scenarios/source-incomplete-no-tests/index.html";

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

async function directChildNames(container: Locator): Promise<string[]> {
  return container.evaluate((el) =>
    [...el.children]
      .filter((child) => child.tagName !== "SUMMARY")
      .map((child) => (child as HTMLElement).dataset.name ?? ""),
  );
}

function folderLocator(page: Page, folderPath: string): Locator {
  return page.locator(`details[data-folder-path="${folderPath}"]`);
}

test.describe("Coverage interactions, metrics, and persistence", () => {
  test("sorts siblings, keeps folders first for File, mixes for Lines, and puts missing values last", { tag: "@flow:coverage-sort-siblings" }, async ({ page }) => {
    await page.setViewportSize(FULL_BAR_VIEWPORT);
    const issues = await openPage(page, LATEST_URL);
    const files = page.getByRole("region", { name: "Files" });
    const rootList = files.locator(".modules");
    const beta = folderLocator(page, "Beta");
    const betaSub = folderLocator(page, "Beta/Sub");

    await expect(folderLocator(page, "apple")).toHaveAttribute("open", "");
    await expect(beta).not.toHaveAttribute("open", "");
    expect(await directChildNames(rootList)).toEqual(["apple", "Beta", "Zebra", "Root.swift"]);

    await files.getByRole("button", { name: "File" }).click();
    expect(await directChildNames(rootList)).toEqual(["Zebra", "Beta", "apple", "Root.swift"]);
    expect(await directChildNames(beta)).toEqual(["Sub", "Other", "Top.swift"]);

    await files.getByRole("button", { name: "Lines" }).click();
    expect(await directChildNames(beta)).toEqual(["Other", "Top.swift", "Sub"]);
    await files.getByRole("button", { name: "Lines" }).click();
    expect(await directChildNames(beta)).toEqual(["Sub", "Top.swift", "Other"]);

    await files.getByRole("button", { name: "Missed" }).first().click();
    expect(await directChildNames(beta)).toEqual(["Other", "Top.swift", "Sub"]);

    await files.getByRole("button", { name: "Regions" }).click();
    expect(await directChildNames(beta)).toEqual(["Other", "Top.swift", "Sub"]);
    expect(await directChildNames(betaSub)).toEqual(["Leaf.swift", "Alpha.swift"]);
    await files.getByRole("button", { name: "Regions" }).click();
    expect(await directChildNames(beta)).toEqual(["Sub", "Top.swift", "Other"]);
    expect(await directChildNames(betaSub)).toEqual(["Leaf.swift", "Alpha.swift"]);

    await files.getByRole("button", { name: "Change" }).first().click();
    expect(await directChildNames(beta)).toEqual(["Other", "Sub", "Top.swift"]);
    expect(await directChildNames(betaSub)).toEqual(["Leaf.swift", "Alpha.swift"]);
    await files.getByRole("button", { name: "Change" }).first().click();
    expect(await directChildNames(beta)).toEqual(["Sub", "Other", "Top.swift"]);
    expect(await directChildNames(betaSub)).toEqual(["Leaf.swift", "Alpha.swift"]);
    expect(issues).toEqual([]);
  });

  test("falls back active sort when Compact mode or viewport width hides the column", { tag: "@flow:coverage-sort-fallback" }, async ({ page }) => {
    await page.setViewportSize(FULL_BAR_VIEWPORT);
    const issues = await openPage(page, LATEST_URL);
    const files = page.getByRole("region", { name: "Files" });
    const linesBtn = files.getByRole("button", { name: "Lines" });
    const regionsBtn = files.getByRole("button", { name: "Regions" });
    const compact = files.getByRole("checkbox", { name: "Compact" });

    await files.getByRole("button", { name: "Missed" }).first().click();
    await compact.check();
    await expect(linesBtn).toHaveAttribute("data-direction", "ascending");

    await compact.uncheck();
    await files.getByRole("button", { name: "Missed" }).nth(1).click();
    await compact.check();
    await expect(regionsBtn).toHaveAttribute("data-direction", "ascending");

    await compact.uncheck();
    await files.getByRole("button", { name: "Overall" }).click();
    await page.setViewportSize(BREAKPOINT_PHONE);
    await expect(linesBtn).toHaveAttribute("data-direction", "ascending");

    await page.setViewportSize(FULL_BAR_VIEWPORT);
    await files.getByRole("button", { name: "Change" }).first().click();
    await page.setViewportSize(BREAKPOINT_PHONE);
    await expect(linesBtn).toHaveAttribute("data-direction", "ascending");

    await page.setViewportSize(FULL_BAR_VIEWPORT);
    await files.getByRole("button", { name: "Change" }).nth(1).click();
    await page.setViewportSize(BREAKPOINT_PHONE);
    await expect(regionsBtn).toHaveAttribute("data-direction", "ascending");
    expect(issues).toEqual([]);
  });

  test("filters a collapsed directory tree, reports empty matches, clears, and works without storage", { tag: "@flow:coverage-filter-tree" }, async ({ page }) => {
    await page.addInitScript(() => {
      Object.defineProperty(window, "localStorage", {
        get() {
          throw new Error("storage blocked");
        },
      });
    });
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openPage(page, LATEST_URL);
    const files = page.getByRole("region", { name: "Files" });
    const filter = files.getByRole("searchbox", { name: "Filter files" });
    const status = page.locator("#file-filter-status");
    const beta = folderLocator(page, "Beta");
    const betaSub = folderLocator(page, "Beta/Sub");

    await expect(status).toBeEmpty();
    await expect(beta).not.toHaveAttribute("open", "");

    await filter.fill("beta/sub/leaf");
    await expect(beta).toHaveAttribute("open", "");
    await expect(betaSub).toHaveAttribute("open", "");
    await expect(files.getByRole("link", { name: /Leaf\.swift/ })).toBeVisible();
    await expect(files.getByRole("link", { name: /Alpha\.swift/ })).toBeHidden();
    await expect(folderLocator(page, "Zebra")).toBeHidden();

    await filter.fill("no-such-file");
    await expect(status).toHaveText("No matching files");
    await expect(beta).toBeHidden();

    await filter.fill("   ");
    await expect(status).toBeEmpty();
    await expect(beta).not.toHaveAttribute("open", "");
    await expect(betaSub).not.toHaveAttribute("open", "");
    await expect(folderLocator(page, "apple")).toHaveAttribute("open", "");
    await expect(folderLocator(page, "Zebra")).toBeVisible();

    const compact = files.getByRole("checkbox", { name: "Compact" });
    await compact.check();
    await expect(page.locator("body")).toHaveClass(/\bcompact\b/);
    await compact.uncheck();
    await expect(page.locator("body")).not.toHaveClass(/\bcompact\b/);
    expect(issues).toEqual([]);
  });

  test("persists manual disclosures per report and Compact mode across reload and navigation", { tag: "@flow:coverage-persist-disclosure" }, async ({ browser }) => {
    const context = await browser.newContext({ baseURL: process.env.REPORT_BASE_URL, viewport: WIDE_VIEWPORT });
    try {
      const page = await context.newPage();
      const issues = await openPage(page, LATEST_URL);
      const files = page.getByRole("region", { name: "Files" });
      const filter = files.getByRole("searchbox", { name: "Filter files" });
      const compact = files.getByRole("checkbox", { name: "Compact" });

      await folderLocator(page, "apple").locator(":scope > summary").click();
      await folderLocator(page, "Beta").locator(":scope > summary").click();
      await folderLocator(page, "Zebra").locator(":scope > summary").click();
      await expect(folderLocator(page, "apple")).not.toHaveAttribute("open", "");
      await expect(folderLocator(page, "Beta")).toHaveAttribute("open", "");
      await expect(folderLocator(page, "Zebra")).toHaveAttribute("open", "");

      await filter.fill("Leaf.swift");
      await expect(folderLocator(page, "Beta/Sub")).toHaveAttribute("open", "");
      await filter.fill("");
      await expect(folderLocator(page, "apple")).not.toHaveAttribute("open", "");
      await expect(folderLocator(page, "Beta")).toHaveAttribute("open", "");
      await expect(folderLocator(page, "Zebra")).toHaveAttribute("open", "");

      const normalPadding = await files.locator("a.row.file").first().evaluate((el) => parseFloat(getComputedStyle(el).paddingTop));
      await compact.check();
      const compactPadding = await files.locator("a.row.file").first().evaluate((el) => parseFloat(getComputedStyle(el).paddingTop));
      expect(compactPadding).toBeLessThan(normalPadding);
      await expect(files.getByRole("button", { name: "Missed" }).first()).toBeHidden();

      await page.reload({ waitUntil: "networkidle" });
      await expect(compact).toBeChecked();
      await expect(folderLocator(page, "apple")).not.toHaveAttribute("open", "");
      await expect(folderLocator(page, "Beta")).toHaveAttribute("open", "");
      await expect(folderLocator(page, "Zebra")).toHaveAttribute("open", "");

      await page.goto(EARLIER_URL, { waitUntil: "networkidle" });
      await expect(files.getByRole("checkbox", { name: "Compact" })).toBeChecked();
      await expect(folderLocator(page, "apple")).toHaveAttribute("open", "");
      await expect(folderLocator(page, "Beta")).not.toHaveAttribute("open", "");
      await expect(folderLocator(page, "Zebra")).not.toHaveAttribute("open", "");
      expect(issues).toEqual([]);
    } finally {
      await context.close();
    }
  });

  test("renders extra metrics, sparklines, dashes, Overall tooltip, no duplicate signs, and non-sticky rail", { tag: "@flow:coverage-extra-metrics" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openPage(page, LATEST_URL);

    const summary = page.getByRole("region", { name: "Coverage summary" });
    const counts = page.getByRole("region", { name: "Coverage counts" });
    const additional = page.getByRole("region", { name: "Additional coverage" });
    await expect(summary.getByRole("heading", { name: "Line coverage" })).toBeVisible();
    await expect(summary.getByRole("heading", { name: "Region coverage" })).toBeVisible();
    await expect(summary.locator("svg")).toHaveCount(2);
    await expect(summary.locator("circle")).toHaveCount(0);
    await expect(counts.getByRole("heading", { name: "Missed lines" })).toBeVisible();
    await expect(counts.getByRole("heading", { name: "Missed regions" })).toBeVisible();
    await expect(counts.getByRole("heading", { name: "Files" })).toBeVisible();
    await expect(additional.getByRole("heading", { name: "Branch coverage" })).toBeVisible();
    await expect(additional.getByRole("heading", { name: "Condition coverage" })).toBeVisible();

    const changeMarks = await page.locator(".change").first().evaluate((el) => ({
      before: getComputedStyle(el, "::before").content,
      after: getComputedStyle(el, "::after").content,
    }));
    expect(changeMarks.before).toBe("none");
    expect(changeMarks.after).toBe("none");

    await page.setViewportSize(STICKY_THRESHOLD_VIEWPORT);
    const beforeScroll = await boxOf(summary);
    const scrolled = await page.evaluate((offset) => {
      window.scrollTo(0, offset);
      return window.scrollY;
    }, SCROLL_OFFSET_PX);
    expect(scrolled).toBeGreaterThan(MIN_SCROLL_OFFSET_PX);
    const afterScroll = await boxOf(summary);
    expect(afterScroll.y).toBeLessThanOrEqual(beforeScroll.y - scrolled + SCROLL_TOLERANCE_PX);

    const files = page.getByRole("region", { name: "Files" });
    await expect(files.locator("a.row.file[data-name='Alpha.swift']")).toContainText("–");
    await expect(files.locator("a.row.file[data-name='Alpha.swift']")).toContainText("new");
    const barTitle = await files.locator("details[data-folder-path='apple'] .bar").first().getAttribute("title");
    expect(barTitle).toMatch(/Overall .*lines.*regions/i);

    await page.setViewportSize(BREAKPOINT_NO_LEGEND);
    const legendBox = await boxOf(files.locator(".legend"));
    expect(legendBox.width).toBeLessThanOrEqual(2);
    expect(issues).toEqual([]);
  });

  test("renders partial-coverage notice with inert hostile title and omits deltas", { tag: "@flow:coverage-incomplete-notice" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openPage(page, INCOMPLETE_URL);
    const notice = page.getByRole("status").filter({ hasText: "Tests failed: coverage may be incomplete." });
    await expect(notice).toBeVisible();
    await expect(notice).toContainText("2 tests failed. No comparison with earlier runs.");
    await expect(notice.getByRole("link", { name: "View test results" })).toHaveAttribute("href", "tests.html");
    await expect(page.getByRole("region", { name: "Files" }).getByRole("button", { name: "Change" })).toHaveCount(0);

    const xssFlag = await page.evaluate(() => (window as unknown as Record<string, unknown>).__covaneTitleXSS);
    expect(xssFlag).toBeUndefined();
    await expect(page.locator("h1 script")).toHaveCount(0);
    await expect(page.getByRole("heading", { level: 1 })).toContainText('<script>window.__covaneTitleXSS = true;</script>');

    await page.goto(INCOMPLETE_NO_TESTS_URL, { waitUntil: "networkidle" });
    const noTestsNotice = page.getByRole("status").filter({ hasText: "Tests failed: coverage may be incomplete." });
    await expect(noTestsNotice).toBeVisible();
    await expect(noTestsNotice.getByRole("link", { name: "View test results" })).toHaveCount(0);
    expect(issues).toEqual([]);
  });

  for (const scheme of ["light", "dark"] as const) {
    for (const viewport of [WIDE_VIEWPORT, PHONE_VIEWPORT]) {
      test(`renders rich coverage cleanly in ${scheme} theme at ${viewport.width}x${viewport.height}`, { tag: "@flow:coverage-theme-layout" }, async ({ page }) => {
        await page.emulateMedia({ colorScheme: scheme });
        await page.setViewportSize(viewport);
        const issues = await openPage(page, LATEST_URL);
        await expectNoPageOverflow(page);

        const headerBox = await boxOf(page.getByRole("banner"));
        const mainBox = await boxOf(page.getByRole("main"));
        const footerBox = await boxOf(page.getByRole("contentinfo"));
        expect(headerBox.y + headerBox.height).toBeLessThanOrEqual(mainBox.y + SUBPIXEL_TOLERANCE_PX);
        expect(mainBox.y + mainBox.height).toBeLessThanOrEqual(footerBox.y + SUBPIXEL_TOLERANCE_PX);

        const files = page.getByRole("region", { name: "Files" });
        const headingBox = await boxOf(files.getByRole("heading", { name: "Files" }));
        const filterBox = await boxOf(files.getByRole("searchbox", { name: "Filter files" }));
        const columnsBox = await boxOf(files.locator(".columns"));
        expect(headingBox.y).toBeLessThan(columnsBox.y);
        expect(filterBox.y + filterBox.height).toBeLessThanOrEqual(columnsBox.y + SUBPIXEL_TOLERANCE_PX);
        expect(issues).toEqual([]);
      });
    }
  }
});

test.describe("Coverage script-disabled fallback", () => {
  test.use({ javaScriptEnabled: false });

  test("keeps page readable with UTC timestamp, visible tab labels, and hidden script controls", { tag: "@flow:coverage-script-disabled" }, async ({ page }) => {
    await page.setViewportSize(PHONE_VIEWPORT);
    const issues = await openPage(page, LATEST_URL);
    await expectNoPageOverflow(page);

    const tabs = page.getByRole("navigation").first();
    for (const name of ["Coverage", "Tests", "History"]) {
      const tab = tabs.getByRole("link", { name });
      await expect(tab).toBeVisible();
      await expect(tab.locator(".tab-icon")).toBeHidden();
      expect((await boxOf(tab.locator(".tab-label"))).width).toBeGreaterThan(SUBPIXEL_TOLERANCE_PX);
    }
    await expect(page.locator("time")).toHaveText("15 Jun 2026 · 12:00 UTC");
    await expect(page.getByRole("searchbox", { name: "Filter files" })).toHaveCount(0);
    await expect(page.getByRole("checkbox", { name: "Compact" })).toHaveCount(0);
    await expect(page.locator("#file-filter-status")).toBeEmpty();
    await expect(folderLocator(page, "apple")).toHaveAttribute("open", "");
    await expect(folderLocator(page, "Beta")).not.toHaveAttribute("open", "");

    await page.goto(THEMED_URL, { waitUntil: "networkidle" });
    await expect(page.locator(".byline")).toContainText('<script>window.__covaneXSS = true;</script>');
    expect(issues).toEqual([]);
  });
});

test.describe("Coverage coarse pointer file filter", () => {
  test.use({ hasTouch: true, isMobile: true, viewport: PHONE_VIEWPORT });

  test("sizes the file filter to at least 16 px on coarse pointers and keeps 14 px on fine pointers", { tag: "@flow:coverage-filter-touch-size" }, async ({ page, browser }) => {
    const issues = await openPage(page, LATEST_URL);
    expect(await page.evaluate(() => matchMedia("(pointer: coarse)").matches)).toBe(true);
    const coarseFontSize = await page.locator("#filter").evaluate((el) => parseFloat(getComputedStyle(el).fontSize));
    expect(coarseFontSize).toBeGreaterThanOrEqual(MIN_TOUCH_INPUT_FONT_PX);

    await page.setViewportSize(WIDE_VIEWPORT);
    const wideCoarseFontSize = await page.locator("#filter").evaluate((el) => parseFloat(getComputedStyle(el).fontSize));
    expect(wideCoarseFontSize).toBeGreaterThanOrEqual(MIN_TOUCH_INPUT_FONT_PX);

    const fineContext = await browser.newContext({
      baseURL: process.env.REPORT_BASE_URL,
      hasTouch: false,
      isMobile: false,
      viewport: WIDE_VIEWPORT,
    });
    try {
      const finePage = await fineContext.newPage();
      const fineIssues = await openPage(finePage, LATEST_URL);
      expect(await finePage.evaluate(() => matchMedia("(pointer: fine)").matches)).toBe(true);
      const fineFontSize = await finePage.locator("#filter").evaluate((el) => parseFloat(getComputedStyle(el).fontSize));
      expect(fineFontSize).toBe(FINE_INPUT_FONT_PX);
      expect(fineIssues).toEqual([]);
    } finally {
      await fineContext.close();
    }
    expect(issues).toEqual([]);
  });
});
