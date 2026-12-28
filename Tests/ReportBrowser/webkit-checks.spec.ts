import { expect, test, type Locator, type Page } from "@playwright/test";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const SCROLL_DISTANCE_PX = 500;
const STICKY_TOP_TOLERANCE_PX = 40;
const SUBPIXEL_TOLERANCE_PX = 1;

const COVERAGE_URL = "/index.html";
const GAPS_URL = "/_scenarios/source-full/coverage/Demo/Gaps.swift.html";
const TESTS_URL = "/_scenarios/tests-failed/tests.html";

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

async function boxOf(locator: Locator) {
  const box = await locator.boundingBox();
  expect(box, "expected element to have a visible bounding box").not.toBeNull();
  return box!;
}

test.describe("Cross-engine sticky, focus, and disclosure checks", () => {
  test("keeps Coverage side rail and Source gap bar sticky while scrolling", { tag: "@flow:webkit-sticky" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = trackPageIssues(page);
    await openPage(page, COVERAGE_URL);

    const rail = page.getByRole("region", { name: "Coverage summary" });
    await expect(rail).toBeVisible();
    await page.evaluate((y) => window.scrollTo(0, y), SCROLL_DISTANCE_PX);
    await expect.poll(async () => (await boxOf(rail)).y).toBeGreaterThanOrEqual(-SUBPIXEL_TOLERANCE_PX);
    expect((await boxOf(rail)).y).toBeLessThanOrEqual(STICKY_TOP_TOLERANCE_PX);

    await openPage(page, GAPS_URL);
    const gapBar = page.getByRole("group", { name: "Gaps in this file" });
    await expect(gapBar).toBeVisible();
    await page.evaluate((y) => window.scrollTo(0, y), SCROLL_DISTANCE_PX);
    await expect.poll(async () => (await boxOf(gapBar)).y).toBeGreaterThanOrEqual(-SUBPIXEL_TOLERANCE_PX);
    expect((await boxOf(gapBar)).y).toBeLessThanOrEqual(STICKY_TOP_TOLERANCE_PX);
    expect(issues).toEqual([]);
  });

  test("navigates source gaps with keyboard shortcuts and updates focus state", { tag: "@flow:webkit-source-keys" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = trackPageIssues(page);
    await openPage(page, GAPS_URL);

    const controls = page.getByRole("group", { name: "Gaps in this file" });
    await expect(controls).toContainText("4 gaps");
    await page.keyboard.press("n");
    await expect(controls).toContainText("Gap 1 of 4");
    expect(await page.locator("#L6").evaluate((el) => el.matches(":target"))).toBe(true);
    await page.keyboard.press("n");
    await expect(controls).toContainText("Gap 2 of 4");
    expect(await page.locator("#L8").evaluate((el) => el.matches(":target"))).toBe(true);
    expect(await page.locator("#L6").evaluate((el) => el.matches(":target"))).toBe(false);
    await page.keyboard.press("p");
    await expect(controls).toContainText("Gap 1 of 4");
    expect(await page.locator("#L6").evaluate((el) => el.matches(":target"))).toBe(true);
    expect(await page.locator("#L8").evaluate((el) => el.matches(":target"))).toBe(false);

    const nextButton = controls.getByRole("button", { name: /Next/ });
    await nextButton.focus();
    await expect(nextButton).toBeFocused();
    await page.keyboard.press("Enter");
    await expect(controls).toContainText("Gap 2 of 4");
    await expect(nextButton).toBeFocused();
    expect(await page.locator("#L8").evaluate((el) => el.matches(":target"))).toBe(true);
    expect(await page.locator("#L6").evaluate((el) => el.matches(":target"))).toBe(false);
    await page.keyboard.press("Enter");
    await expect(controls).toContainText("Gap 3 of 4");
    await expect(nextButton).toBeFocused();
    expect(await page.locator("#L40").evaluate((el) => el.matches(":target"))).toBe(true);
    expect(await page.locator("#L8").evaluate((el) => el.matches(":target"))).toBe(false);
    expect(issues).toEqual([]);
  });

  test("toggles Coverage module and Tests suite disclosures with persistence", { tag: "@flow:webkit-disclosure" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = trackPageIssues(page);
    await openPage(page, COVERAGE_URL);

    const betaModule = page.locator('details.module[data-name="Beta"]');
    await expect(betaModule).not.toHaveAttribute("open", "");
    await betaModule.locator(":scope > summary").click();
    await expect(betaModule).toHaveAttribute("open", "");

    await page.reload({ waitUntil: "networkidle" });
    await expect(page.locator('details.module[data-name="Beta"]')).toHaveAttribute("open", "");

    await openPage(page, TESTS_URL);
    const firstSuite = page.locator("details.suite").first();
    const wasOpen = (await firstSuite.getAttribute("open")) !== null;
    await firstSuite.locator(":scope > summary").click();
    if (wasOpen) {
      await expect(firstSuite).not.toHaveAttribute("open", "");
    } else {
      await expect(firstSuite).toHaveAttribute("open", "");
    }
    expect(issues).toEqual([]);
  });
});
