import { expect, test, type Page } from "@playwright/test";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const PHONE_VIEWPORT = { width: 390, height: 844 };

function trackPageIssues(page: Page): string[] {
  const issues: string[] = [];
  const origin = new URL(process.env.REPORT_BASE_URL!).origin;
  page.on("pageerror", (error) => issues.push(`pageerror: ${error.message}`));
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
  return issues;
}

async function expectNoPageOverflow(page: Page) {
  const overflow = await page.evaluate(() => ({
    scrollWidth: document.documentElement.scrollWidth,
    clientWidth: document.documentElement.clientWidth,
  }));
  expect(overflow.scrollWidth).toBeLessThanOrEqual(overflow.clientWidth);
}

test.describe("Real report localhost smoke pass", () => {
  for (const scheme of ["light", "dark"] as const) {
    for (const viewport of [WIDE_VIEWPORT, PHONE_VIEWPORT]) {
      test(`navigates Coverage, Source, and Tests cleanly in ${scheme} theme at ${viewport.width}x${viewport.height}`, { tag: "@flow:smoke-real-report" }, async ({ page }) => {
        await page.emulateMedia({ colorScheme: scheme });
        await page.setViewportSize(viewport);
        const issues = trackPageIssues(page);

        await page.goto("/index.html", { waitUntil: "networkidle" });
        await page.evaluate(() => document.fonts.ready);

        await expect(page.getByRole("banner")).toBeVisible();
        await expect(page.getByRole("heading", { name: "Line coverage" })).toBeVisible();
        const filesRegion = page.getByRole("region", { name: "Files" });
        await expect(filesRegion).toBeVisible();
        await expectNoPageOverflow(page);

        // Expand collapsed module disclosures until a real source file link is visible.
        const fileLink = filesRegion.locator('a.file[href^="coverage/"]').first();
        while (!(await fileLink.isVisible())) {
          const collapsed = filesRegion.locator("details:not([open]) > summary").first();
          await expect(collapsed).toBeVisible();
          await collapsed.click();
        }
        await fileLink.click();
        await page.waitForLoadState("networkidle");

        await expect(page).toHaveURL(/\/coverage\/.+\.html$/);
        await expect(page.locator("table.source")).toBeVisible();
        expect(await page.locator("table.source tr").count()).toBeGreaterThan(0);
        await expectNoPageOverflow(page);

        await page.getByRole("link", { name: /All files/ }).click();
        await page.waitForLoadState("networkidle");
        await expect(page).toHaveURL(/\/index\.html$/);

        const testsTab = page.getByRole("navigation").first().getByRole("link", { name: "Tests" });
        if ((await testsTab.count()) > 0) {
          await testsTab.click();
          await page.waitForLoadState("networkidle");
          await expect(page).toHaveURL(/\/tests\.html$/);
          await expect(page.getByRole("main")).toBeVisible();
          await expect(page.getByRole("navigation").first().getByRole("link", { name: "Tests" })).toHaveAttribute(
            "aria-current",
            "page",
          );
          await expectNoPageOverflow(page);
        }

        expect(issues).toEqual([]);
      });
    }
  }
});
