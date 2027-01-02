import { expect, test, type Locator, type Page } from "./web-coverage.js";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const PHONE_VIEWPORT = { width: 390, height: 844 };
const BREAKPOINT_WIDE = { width: 571, height: 800 };
const BREAKPOINT_PHONE = { width: 570, height: 800 };
const SOURCE_TOP_MARGIN_PX = 56;
const COARSE_SOURCE_TOP_MARGIN_PX = 68;
const COARSE_GAP_BAR_HEIGHT_PX = 56;
const LANDING_TOLERANCE_PX = 4;
const SUBPIXEL_TOLERANCE_PX = 1;
const MIN_HORIZONTAL_SCROLL_PX = 100;
const GUTTER_CLIP_WIDTH_PX = 520;
const GUTTER_LAST_CAPTURE_LINE = 10;
const GAP_LINES = [6, 8, 40, 85];
const RUN_SNAPSHOTS = process.env.REPORT_SNAPSHOTS === "1";

const FULL_GAPS_URL = "/_scenarios/source-full/coverage/Demo/Gaps.swift.html";
const CLEAN_URL = "/_scenarios/source-full/coverage/Demo/Clean.swift.html";
const SINGLE_GAP_URL = "/_scenarios/source-full/coverage/Demo/SingleGap.swift.html";
const EMPTY_URL = "/_scenarios/source-full/coverage/Demo/Empty.swift.html";
const INCOMPLETE_URL = "/_scenarios/source-incomplete/coverage/Demo/Gaps.swift.html";
const INCOMPLETE_NO_TESTS_URL = "/_scenarios/source-incomplete-no-tests/coverage/Demo/Gaps.swift.html";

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

async function openSourcePage(page: Page, url: string): Promise<string[]> {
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

async function rowTargetStyle(page: Page, line: number) {
  return page.locator(`#L${line}`).evaluate((row) => ({
    codeBg: getComputedStyle(row.children[2]).backgroundColor,
    numShadow: getComputedStyle(row.children[0]).boxShadow,
    numWeight: getComputedStyle(row.children[0]).fontWeight,
  }));
}

async function expectRowAtLandingLine(page: Page, line: number, topMarginPx = SOURCE_TOP_MARGIN_PX) {
  await expect
    .poll(async () => Math.abs((await boxOf(page.locator(`#L${line}`))).y - topMarginPx))
    .toBeLessThanOrEqual(LANDING_TOLERANCE_PX);
  const rowBox = await boxOf(page.locator(`#L${line}`));
  const gapBarBox = await boxOf(page.getByRole("group", { name: "Gaps in this file" }));
  expect(rowBox.y).toBeGreaterThanOrEqual(gapBarBox.y + gapBarBox.height - SUBPIXEL_TOLERANCE_PX);
  expect(rowBox.y).toBeLessThanOrEqual(topMarginPx + LANDING_TOLERANCE_PX);
}

test.describe("Source navigation and gaps", () => {
  test("traverses all gaps with Previous and Next buttons and updates disabled states", { tag: "@flow:source-gap-buttons" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openSourcePage(page, FULL_GAPS_URL);
    const controls = page.getByRole("group", { name: "Gaps in this file" });
    const prev = controls.getByRole("button", { name: /Previous/ });
    const next = controls.getByRole("button", { name: /Next/ });

    await expect(controls).toContainText("4 gaps");
    await expect(prev).toBeDisabled();
    await expect(next).toBeEnabled();
    await expect(prev).toHaveAttribute("aria-keyshortcuts", "p");
    await expect(next).toHaveAttribute("aria-keyshortcuts", "n");

    const minimapLinks = page.getByRole("navigation", { name: "Missed lines" }).getByRole("link");
    await expect(minimapLinks).toHaveCount(GAP_LINES.length);

    for (let i = 0; i < GAP_LINES.length; i += 1) {
      await next.click();
      await expect(controls).toContainText(`Gap ${i + 1} of ${GAP_LINES.length}`);
      await expect(page).toHaveURL(new RegExp(`#L${GAP_LINES[i]}$`));
      await expectRowAtLandingLine(page, GAP_LINES[i]);
      if (i === 0) {
        await expect(prev).toBeDisabled();
      } else {
        await expect(prev).toBeEnabled();
      }
    }
    await expect(next).toBeDisabled();
    expect((await boxOf(controls)).y).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX);

    await prev.click();
    await expect(controls).toContainText(`Gap ${GAP_LINES.length - 1} of ${GAP_LINES.length}`);
    await expect(page).toHaveURL(new RegExp(`#L${GAP_LINES[GAP_LINES.length - 2]}$`));
    await expect(next).toBeEnabled();
    expect(issues).toEqual([]);
  });

  test("navigates gaps with N and P keyboard shortcuts and ignores modified keys", { tag: "@flow:source-gap-keys" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openSourcePage(page, FULL_GAPS_URL);
    const controls = page.getByRole("group", { name: "Gaps in this file" });

    await page.keyboard.press("n");
    await expect(controls).toContainText("Gap 1 of 4");
    await expect(page).toHaveURL(/#L6$/);

    await page.keyboard.press("Shift+N");
    await expect(controls).toContainText("Gap 2 of 4");
    await expect(page).toHaveURL(/#L8$/);

    await page.keyboard.press("Control+n");
    await expect(controls).toContainText("Gap 2 of 4");

    await page.keyboard.press("p");
    await expect(controls).toContainText("Gap 1 of 4");
    await expect(page).toHaveURL(/#L6$/);
    expect(issues).toEqual([]);
  });

  test("moves target highlight across gap buttons, P/N keys, and minimap without growing history", { tag: "@flow:source-target-highlight" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openSourcePage(page, FULL_GAPS_URL);
    const controls = page.getByRole("group", { name: "Gaps in this file" });
    const prev = controls.getByRole("button", { name: /Previous/ });
    const next = controls.getByRole("button", { name: /Next/ });
    const minimap = page.getByRole("navigation", { name: "Missed lines" });

    const plainStyle = await rowTargetStyle(page, 6);

    await minimap.getByRole("link", { name: "Jump to line 40" }).click();
    await expect(page).toHaveURL(/#L40$/);
    const targetStyle = await rowTargetStyle(page, 40);
    expect(targetStyle.codeBg).not.toBe(plainStyle.codeBg);
    expect(targetStyle.numShadow).not.toBe(plainStyle.numShadow);

    const historyAfterMinimap = await page.evaluate(() => history.length);

    await next.click();
    await expect(page).toHaveURL(/#L85$/);
    await expectRowAtLandingLine(page, 85);
    expect(await rowTargetStyle(page, 85)).toEqual(targetStyle);
    expect(await rowTargetStyle(page, 40)).toEqual(plainStyle);
    expect(await page.evaluate(() => history.length)).toBe(historyAfterMinimap);

    await prev.click();
    await expect(page).toHaveURL(/#L40$/);
    await expectRowAtLandingLine(page, 40);
    expect(await rowTargetStyle(page, 40)).toEqual(targetStyle);
    expect(await rowTargetStyle(page, 85)).toEqual(plainStyle);
    expect(await page.evaluate(() => history.length)).toBe(historyAfterMinimap);

    await page.keyboard.press("p");
    await expect(page).toHaveURL(/#L8$/);
    await expectRowAtLandingLine(page, 8);
    expect(await rowTargetStyle(page, 8)).toEqual(targetStyle);
    expect(await rowTargetStyle(page, 40)).toEqual(plainStyle);

    await page.keyboard.press("n");
    await expect(page).toHaveURL(/#L40$/);
    await expectRowAtLandingLine(page, 40);
    expect(await rowTargetStyle(page, 40)).toEqual(targetStyle);
    expect(await rowTargetStyle(page, 8)).toEqual(plainStyle);
    expect(await page.evaluate(() => history.length)).toBe(historyAfterMinimap);

    await minimap.getByRole("link", { name: "Jump to line 6" }).click();
    await expect(page).toHaveURL(/#L6$/);
    expect(await rowTargetStyle(page, 6)).toEqual(targetStyle);
    expect(await rowTargetStyle(page, 40)).toEqual(plainStyle);

    await page.evaluate(() => window.scrollTo(0, 0));
    await next.click();
    await expect(page).toHaveURL(/#L6$/);
    await expectRowAtLandingLine(page, 6);
    expect(await rowTargetStyle(page, 6)).toEqual(targetStyle);

    await next.focus();
    await expect(next).toBeFocused();
    await page.keyboard.press("Enter");
    await expect(page).toHaveURL(/#L8$/);
    await expect(controls).toContainText("Gap 2 of 4");
    await expect(next).toBeFocused();
    expect(await rowTargetStyle(page, 8)).toEqual(targetStyle);
    expect(await rowTargetStyle(page, 6)).toEqual(plainStyle);

    await page.keyboard.press("Enter");
    await expect(page).toHaveURL(/#L40$/);
    await expect(controls).toContainText("Gap 3 of 4");
    await expect(next).toBeFocused();
    expect(await rowTargetStyle(page, 40)).toEqual(targetStyle);
    expect(await rowTargetStyle(page, 8)).toEqual(plainStyle);
    expect(issues).toEqual([]);
  });

  test("keeps gap navigation working when opened with non-selector fragments", { tag: "@flow:source-invalid-fragment" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const controls = page.getByRole("group", { name: "Gaps in this file" });
    const prev = controls.getByRole("button", { name: /Previous/ });
    const next = controls.getByRole("button", { name: /Next/ });
    const issues = trackPageIssues(page);

    for (const fragment of ["#40", "#L6:2", "#section.1", "#%E0%A4%A"]) {
      await page.goto("about:blank");
      await page.goto(`${FULL_GAPS_URL}${fragment}`, { waitUntil: "networkidle" });
      await page.evaluate(() => document.fonts.ready);
      await expect(controls, fragment).toContainText("4 gaps");
      await expect(prev, fragment).toBeVisible();
      await expect(prev, fragment).toBeDisabled();
      await expect(next, fragment).toBeVisible();
      await expect(next, fragment).toBeEnabled();

      await page.keyboard.press("n");
      await expect(controls, fragment).toContainText("Gap 1 of 4");
      await expect(page, fragment).toHaveURL(/#L6$/);
      await expectRowAtLandingLine(page, 6);

      await next.click();
      await expect(controls, fragment).toContainText("Gap 2 of 4");
      await expect(page, fragment).toHaveURL(/#L8$/);
      await expectRowAtLandingLine(page, 8);

      await page.keyboard.press("p");
      await expect(controls, fragment).toContainText("Gap 1 of 4");
      await expect(page, fragment).toHaveURL(/#L6$/);
      await expectRowAtLandingLine(page, 6);
    }

    await page.goto("about:blank");
    await page.goto(`${FULL_GAPS_URL}#L40`, { waitUntil: "networkidle" });
    await page.evaluate(() => document.fonts.ready);
    await expect(controls).toContainText("Gap 3 of 4");
    await expectRowAtLandingLine(page, 40);
    expect(issues).toEqual([]);
  });

  test("follows minimap links and reloads line anchors below the sticky gap bar", { tag: "@flow:source-minimap-anchors" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openSourcePage(page, FULL_GAPS_URL);
    const minimap = page.getByRole("navigation", { name: "Missed lines" });
    const controls = page.getByRole("group", { name: "Gaps in this file" });

    await minimap.getByRole("link", { name: "Jump to line 40" }).click();
    await expect(page).toHaveURL(/#L40$/);
    await expect(controls).toContainText("Gap 3 of 4");
    await expectRowAtLandingLine(page, 40);
    const targetStyle = await page.locator("#L40").evaluate((row) => ({
      codeBg: getComputedStyle(row.children[2]).backgroundColor,
      numShadow: getComputedStyle(row.children[0]).boxShadow,
    }));
    const plainStyle = await page.locator("#L10").evaluate((row) => ({
      codeBg: getComputedStyle(row.children[2]).backgroundColor,
      numShadow: getComputedStyle(row.children[0]).boxShadow,
    }));
    expect(targetStyle.codeBg).not.toBe(plainStyle.codeBg);
    expect(targetStyle.numShadow).not.toBe(plainStyle.numShadow);

    await page.reload({ waitUntil: "networkidle" });
    await expect(page).toHaveURL(/#L40$/);
    await expect(controls).toContainText("Gap 3 of 4");
    await expectRowAtLandingLine(page, 40);
    const reloadedBg = await page.locator("#L40 td").nth(2).evaluate((el) => getComputedStyle(el).backgroundColor);
    expect(reloadedBg).toBe(targetStyle.codeBg);
    expect(issues).toEqual([]);
  });

  test("keeps gutter columns pinned during horizontal code scroll without page overflow", { tag: "@flow:source-gutter-pinned" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openSourcePage(page, FULL_GAPS_URL);

    const pageOverflow = await page.evaluate(() => ({
      scrollWidth: document.documentElement.scrollWidth,
      clientWidth: document.documentElement.clientWidth,
    }));
    expect(pageOverflow.scrollWidth).toBeLessThanOrEqual(pageOverflow.clientWidth);

    const numCell = page.locator("#L1 td").nth(0);
    const countCell = page.locator("#L1 td").nth(1);
    const numBefore = await boxOf(numCell);
    const countBefore = await boxOf(countCell);
    expect(countBefore.width).toBeGreaterThan(0);
    expect(countBefore.height).toBeGreaterThanOrEqual(numBefore.height - SUBPIXEL_TOLERANCE_PX);

    const scrolled = await page.locator("main").evaluate((el) => {
      el.scrollLeft = el.scrollWidth;
      return el.scrollLeft;
    });
    expect(scrolled).toBeGreaterThan(MIN_HORIZONTAL_SCROLL_PX);

    const numAfter = await boxOf(numCell);
    const countAfter = await boxOf(countCell);
    expect(Math.abs(numAfter.x - numBefore.x)).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX);
    expect(Math.abs(countAfter.x - countBefore.x)).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX);
    await expect(page.locator("#L4").getByText("suffix-end-marker")).toBeVisible();
    expect(issues).toEqual([]);
  });

  test("handles no-gap, empty, and single-gap files", { tag: "@flow:source-gap-count-states" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openSourcePage(page, CLEAN_URL);
    await expect(page.getByRole("group", { name: "Gaps in this file" })).toContainText("No gaps");
    await expect(page.getByRole("button", { name: /Next|Previous/ })).toHaveCount(0);
    await expect(page.getByRole("navigation", { name: "Missed lines" })).toHaveCount(0);
    const cleanPadding = await page.locator("main").evaluate((el) => parseFloat(getComputedStyle(el).paddingBottom));
    await page.goto(FULL_GAPS_URL, { waitUntil: "networkidle" });
    const gapsPadding = await page.locator("main").evaluate((el) => parseFloat(getComputedStyle(el).paddingBottom));
    expect(gapsPadding).toBeGreaterThan(cleanPadding);

    await page.goto(EMPTY_URL, { waitUntil: "networkidle" });
    await expect(page.getByRole("group", { name: "Gaps in this file" })).toContainText("No gaps");
    await expect(page.getByRole("button", { name: /Next|Previous/ })).toHaveCount(0);

    await page.goto(SINGLE_GAP_URL, { waitUntil: "networkidle" });
    await expect(page.getByRole("group", { name: "Gaps in this file" })).toContainText(/\b1 gap\b/);
    await expect(page.getByRole("navigation", { name: "Missed lines" }).getByRole("link")).toHaveCount(1);
    expect(issues).toEqual([]);
  });

  test("shows partial-coverage notice with conditional test results link", { tag: "@flow:source-incomplete-notice" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openSourcePage(page, INCOMPLETE_URL);
    const notice = page.getByRole("status").filter({ hasText: "Tests failed: coverage may be incomplete." });
    await expect(notice).toBeVisible();
    await expect(page.getByRole("navigation").getByRole("link", { name: "Tests" })).toBeVisible();
    await notice.getByRole("link", { name: "View test results" }).click();
    await expect(page).toHaveURL(/\/_scenarios\/source-incomplete\/tests\.html$/);

    await page.goto(INCOMPLETE_NO_TESTS_URL, { waitUntil: "networkidle" });
    const noTestsNotice = page.getByRole("status").filter({ hasText: "Tests failed: coverage may be incomplete." });
    await expect(noTestsNotice).toBeVisible();
    await expect(noTestsNotice.getByRole("link", { name: "View test results" })).toHaveCount(0);
    await expect(page.getByRole("navigation").getByRole("link", { name: "Tests" })).toHaveCount(0);
    expect(issues).toEqual([]);
  });

  test("keeps hostile sample text inert and readable", { tag: "@flow:source-inert-text" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openSourcePage(page, FULL_GAPS_URL);
    const xssFlag = await page.evaluate(() => (window as unknown as Record<string, unknown>).__covaneXSS);
    expect(xssFlag).toBeUndefined();
    await expect(page.locator("#L3 img, #L3 script")).toHaveCount(0);
    await expect(page.locator("#L3")).toContainText("<script>window.__covaneXSS = true;</script>");
    await expect(page.locator("#L3")).toContainText('<img src=x onerror=\\"window.__covaneXSS = true\\">');
    expect(issues).toEqual([]);
  });

  test("keeps header order, return link, active tab, and responsive typography across breakpoints", { tag: "@flow:source-header-layout" }, async ({ page }) => {
    await page.setViewportSize(BREAKPOINT_WIDE);
    const issues = await openSourcePage(page, FULL_GAPS_URL);

    const tabs = page.getByRole("navigation").first();
    const coverageTab = tabs.getByRole("link", { name: "Coverage" });
    await expect(coverageTab).toHaveAttribute("aria-current", "page");
    const backLink = page.getByRole("link", { name: /All files/ });
    const fileHeading = page.getByRole("heading", { level: 2, name: /Gaps\.swift/ });
    const totals = page.getByRole("region", { name: "File coverage" });
    const gapBar = page.getByRole("group", { name: "Gaps in this file" });
    const table = page.getByRole("table");

    expect((await boxOf(tabs)).y).toBeLessThanOrEqual((await boxOf(fileHeading)).y);
    const backBox = await boxOf(backLink);
    const headingBox = await boxOf(fileHeading);
    expect(backBox.x < headingBox.x || backBox.y + backBox.height <= headingBox.y + SUBPIXEL_TOLERANCE_PX).toBe(true);
    expect((await boxOf(totals)).y + (await boxOf(totals)).height).toBeLessThanOrEqual(
      (await boxOf(gapBar)).y + SUBPIXEL_TOLERANCE_PX,
    );
    expect((await boxOf(gapBar)).y + (await boxOf(gapBar)).height).toBeLessThanOrEqual(
      (await boxOf(table)).y + SUBPIXEL_TOLERANCE_PX,
    );

    const wideFonts = await page.evaluate(() => {
      const code = getComputedStyle(document.querySelector("td code")!);
      const table = getComputedStyle(document.querySelector("table")!);
      return {
        path: getComputedStyle(document.querySelector("h2")!).fontSize,
        code: code.fontSize,
        table: table.fontSize,
        codeFamily: code.fontFamily,
        tableFamily: table.fontFamily,
      };
    });
    expect(wideFonts.path).toBe("16px");
    expect(wideFonts.code).toBe("12.5px");
    expect(wideFonts.code).toBe(wideFonts.table);
    expect(wideFonts.codeFamily).toBe(wideFonts.tableFamily);

    await page.setViewportSize(BREAKPOINT_PHONE);
    const phoneFonts = await page.evaluate(() => ({
      path: getComputedStyle(document.querySelector("h2")!).fontSize,
      code: getComputedStyle(document.querySelector("td code")!).fontSize,
    }));
    expect(phoneFonts.path).toBe("13px");
    expect(phoneFonts.code).toBe("11px");

    await backLink.click();
    await expect(page).toHaveURL(/\/_scenarios\/source-full\/index\.html$/);
    expect(issues).toEqual([]);
  });

  for (const scheme of ["light", "dark"] as const) {
    for (const viewport of [WIDE_VIEWPORT, PHONE_VIEWPORT]) {
      test(`renders without overflow in ${scheme} theme at ${viewport.width}x${viewport.height}`, { tag: "@flow:source-theme-layout" }, async ({ page }) => {
        await page.emulateMedia({ colorScheme: scheme });
        await page.setViewportSize(viewport);
        const issues = await openSourcePage(page, FULL_GAPS_URL);

        const overflow = await page.evaluate(() => ({
          scrollWidth: document.documentElement.scrollWidth,
          clientWidth: document.documentElement.clientWidth,
        }));
        expect(overflow.scrollWidth).toBeLessThanOrEqual(overflow.clientWidth);

        const gapBar = await boxOf(page.getByRole("group", { name: "Gaps in this file" }));
        expect(gapBar.x).toBeGreaterThanOrEqual(0);
        expect(gapBar.x + gapBar.width).toBeLessThanOrEqual(viewport.width + SUBPIXEL_TOLERANCE_PX);
        await expect(page.locator("#L6")).toContainText("café");
        await expect(page.locator("#L5")).toContainText("12.3k");
        expect(issues).toEqual([]);
      });
    }
  }

  for (const scheme of ["light", "dark"] as const) {
    test(`matches source gutter baseline (${scheme})`, { tag: "@flow:source-gutter-pixels" }, async ({ page }) => {
      test.skip(!RUN_SNAPSHOTS, "Pixel baselines run in the pinned Linux container (npm run test:container).");
      await page.emulateMedia({ colorScheme: scheme });
      await page.setViewportSize(WIDE_VIEWPORT);
      const issues = await openSourcePage(page, FULL_GAPS_URL);

      const firstRow = await boxOf(page.locator("#L1"));
      const lastRow = await boxOf(page.locator(`#L${GUTTER_LAST_CAPTURE_LINE}`));
      await expect(page).toHaveScreenshot(`source-gutter-wide-${scheme}.png`, {
        fullPage: false,
        clip: {
          x: Math.max(0, Math.floor(firstRow.x)),
          y: Math.max(0, Math.floor(firstRow.y)),
          width: GUTTER_CLIP_WIDTH_PX,
          height: Math.ceil(lastRow.y + lastRow.height - firstRow.y),
        },
      });
      expect(issues).toEqual([]);
    });
  }
});

test.describe("Source script-disabled fallback", () => {
  test.use({ javaScriptEnabled: false });

  test("keeps buttons hidden while minimap and line anchors navigate", { tag: "@flow:source-script-disabled" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openSourcePage(page, FULL_GAPS_URL);

    const controls = page.getByRole("group", { name: "Gaps in this file" });
    await expect(controls).toContainText("4 gaps");
    await expect(controls.getByRole("button")).toHaveCount(0);

    await page.getByRole("navigation", { name: "Missed lines" }).getByRole("link", { name: "Jump to line 85" }).click();
    await expect(page).toHaveURL(/#L85$/);
    await expectRowAtLandingLine(page, 85);

    await page.locator("#L6").getByRole("link", { name: "6" }).click();
    await expect(page).toHaveURL(/#L6$/);
    await expectRowAtLandingLine(page, 6);
    expect(issues).toEqual([]);
  });
});

test.describe("Source coarse pointer navigation", () => {
  test.use({ hasTouch: true, isMobile: true, viewport: PHONE_VIEWPORT });

  test("lands lines 68 px from the top below the taller gap bar", { tag: "@flow:source-coarse-landing-line" }, async ({ page }) => {
    const issues = await openSourcePage(page, FULL_GAPS_URL);
    expect(await page.evaluate(() => matchMedia("(pointer: coarse)").matches)).toBe(true);

    const controls = page.getByRole("group", { name: "Gaps in this file" });
    expect((await boxOf(controls)).height).toBeGreaterThanOrEqual(COARSE_GAP_BAR_HEIGHT_PX - SUBPIXEL_TOLERANCE_PX);

    await controls.getByRole("button", { name: /Next/ }).click();
    await expect(page).toHaveURL(/#L6$/);
    await expectRowAtLandingLine(page, 6, COARSE_SOURCE_TOP_MARGIN_PX);

    await page.getByRole("navigation", { name: "Missed lines" }).getByRole("link", { name: "Jump to line 40" }).click();
    await expect(page).toHaveURL(/#L40$/);
    await expectRowAtLandingLine(page, 40, COARSE_SOURCE_TOP_MARGIN_PX);

    await page.locator("#L20").getByRole("link", { name: "20" }).click();
    await expect(page).toHaveURL(/#L20$/);
    await expectRowAtLandingLine(page, 20, COARSE_SOURCE_TOP_MARGIN_PX);
    expect(issues).toEqual([]);
  });
});
