import { expect, test, type Locator, type Page } from "./web-coverage.js";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const PHONE_VIEWPORT = { width: 390, height: 844 };
const SUBPIXEL_TOLERANCE_PX = 1;

const UNAVAILABLE_LINKED_URL = "/_scenarios/unavailable-linked/tests/3333333/index.html";
const UNAVAILABLE_LINKED_TESTS_URL = "/_scenarios/unavailable-linked/tests/3333333/tests.html";
const UNAVAILABLE_EMPTY_URL = "/_scenarios/unavailable-empty/index.html";
const UNAVAILABLE_EMPTY_TESTS_URL = "/_scenarios/unavailable-empty/tests.html";
const TESTS_FAILED_URL = "/_scenarios/tests-failed/tests.html";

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

test.describe("Unavailable runs and empty Tests reason", () => {
  test("shows metric placeholder cards, reason heading, failures, and next-step links", { tag: "@flow:unavailable-reason-links" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openPage(page, TESTS_FAILED_URL);
    const testsFailureHeadingStyle = await page.getByRole("heading", { name: "Failures" }).evaluate((el) => {
      const style = getComputedStyle(el);
      return { fontSize: style.fontSize, lineHeight: style.lineHeight, color: style.color };
    });

    await page.goto(UNAVAILABLE_LINKED_URL, { waitUntil: "networkidle" });
    await page.evaluate(() => document.fonts.ready);
    const summary = page.getByRole("region", { name: "Coverage summary" });
    await expect(summary.getByRole("heading", { name: "Line coverage" })).toBeVisible();
    await expect(summary.getByRole("heading", { name: "Region coverage" })).toBeVisible();
    await expect(summary.getByText("No data for this run")).toHaveCount(2);

    const reasonHeading = page.getByRole("heading", { name: "The package tests failed" });
    await expect(reasonHeading).toBeVisible();
    await expect(page.getByText("Coverage unavailable")).toHaveCount(0);

    // Failures heading inside no-data keeps tests.html typography instead of display heading style.
    const noDataFailureHeadingStyle = await page.getByRole("heading", { name: "Failures" }).evaluate((el) => {
      const style = getComputedStyle(el);
      return { fontSize: style.fontSize, lineHeight: style.lineHeight, color: style.color };
    });
    expect(noDataFailureHeadingStyle).toEqual(testsFailureHeadingStyle);
    const reasonStyle = await reasonHeading.evaluate((el) => getComputedStyle(el).fontSize);
    expect(noDataFailureHeadingStyle.fontSize).not.toBe(reasonStyle);

    await expect(page.getByRole("link", { name: "View CI run" })).toHaveAttribute("href", "https://ci.example/runs/42");
    await expect(page.getByRole("link", { name: "Last run with coverage: 1111111" })).toHaveAttribute(
      "href",
      "../1111111/index.html",
    );

    const allTestsLink = page.getByRole("link", { name: "All test results" });
    await expect(allTestsLink).toHaveAttribute("href", "tests.html");
    await allTestsLink.click();
    await expect(page).toHaveURL(new RegExp(`${UNAVAILABLE_LINKED_TESTS_URL}$`));
    await expect(page.getByRole("article").filter({ hasText: "Alpha.Core.Parser · rejectsEmpty()" })).toBeVisible();
    expect(issues).toEqual([]);
  });

  test("renders escaped hostile reason on unavailable Coverage and empty Tests pages", { tag: "@flow:unavailable-escaped-reason" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openPage(page, UNAVAILABLE_EMPTY_URL);

    expect(await page.evaluate(() => (window as unknown as { __covaneXSS?: unknown }).__covaneXSS)).toBeUndefined();
    expect(await page.evaluate(() => (window as unknown as { __covaneTitleXSS?: unknown }).__covaneTitleXSS)).toBeUndefined();

    await expect(page.getByRole("heading", { name: "<Tests> did not run & failed" })).toBeVisible();
    await expect(page.getByRole("heading", { level: 1 })).toContainText('Kit <script>window.__covaneTitleXSS = true;</script> & Co');
    await expect(page.getByText("No earlier run has data")).toBeVisible();
    await expect(page.getByRole("link", { name: "All test results" })).toHaveCount(0);
    await expect(page.getByRole("heading", { name: "Failures" })).toHaveCount(0);

    await page.getByRole("navigation").first().getByRole("link", { name: "Tests" }).click();
    await expect(page).toHaveURL(new RegExp(`${UNAVAILABLE_EMPTY_TESTS_URL}$`));
    await expect(page.getByRole("heading", { name: "No test results" })).toBeVisible();
    await expect(page.getByText("<Tests> did not run & failed")).toBeVisible();
    await expect(page.getByText("Tests passed")).toHaveCount(0);
    expect(issues).toEqual([]);
  });

  for (const scheme of ["light", "dark"] as const) {
    for (const [label, viewport] of [
      ["wide", WIDE_VIEWPORT],
      ["phone", PHONE_VIEWPORT],
    ] as const) {
      test(`lays out unavailable page cleanly in ${scheme} theme at ${label} width`, { tag: "@flow:unavailable-theme-layout" }, async ({ page }) => {
        await page.emulateMedia({ colorScheme: scheme });
        await page.setViewportSize(viewport);
        const issues = await openPage(page, UNAVAILABLE_LINKED_URL);

        await expectNoPageOverflow(page);
        const summary = await boxOf(page.getByRole("region", { name: "Coverage summary" }));
        const reason = await boxOf(page.getByRole("heading", { name: "The package tests failed" }));
        if (label === "wide") {
          expect(summary.x + summary.width).toBeLessThanOrEqual(reason.x + SUBPIXEL_TOLERANCE_PX);
        } else {
          expect(summary.y + summary.height).toBeLessThanOrEqual(reason.y + SUBPIXEL_TOLERANCE_PX);
        }
        expect(issues).toEqual([]);
      });
    }
  }
});

test.describe("Unavailable script-disabled fallback", () => {
  test.use({ javaScriptEnabled: false });

  test("keeps reason, failures, and links usable without scripts", { tag: "@flow:unavailable-script-disabled" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openPage(page, UNAVAILABLE_LINKED_URL);

    await expect(page.getByRole("heading", { name: "The package tests failed" })).toBeVisible();
    await expect(page.getByRole("article").filter({ hasText: "Alpha.Core.Parser · rejectsEmpty()" })).toBeVisible();
    await page.getByRole("link", { name: "All test results" }).click();
    await expect(page).toHaveURL(new RegExp(`${UNAVAILABLE_LINKED_TESTS_URL}$`));
    await expect(page.getByRole("region", { name: "All groups" })).toBeVisible();
    expect(issues).toEqual([]);
  });
});
