import { expect, test, type Locator, type Page } from "./web-coverage.js";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const FULL_BAR_VIEWPORT = { width: 1600, height: 900 };
const PHONE_VIEWPORT = { width: 390, height: 844 };
const NARROW_ICONS_VIEWPORT = { width: 280, height: 700 };
const TOUCH_TARGET_PX = 44;
const SUBPIXEL_TOLERANCE_PX = 1;

const EARLIER_URL = "/_scenarios/linked/tests/1111111/index.html";
const LATEST_URL = "/_scenarios/linked/tests/2222222/index.html";
const THEMED_URL = "/_scenarios/coverage-themed/index.html";
const SOURCE_GAPS_URL = "/_scenarios/source-full/coverage/Demo/Gaps.swift.html";
const HISTORY_DENSE_URL = "/_scenarios/history-dense/index.html";

function trackPageIssues(page: Page, allowFailedUrls: string[] = []): string[] {
  const issues: string[] = [];
  const origin = new URL(process.env.REPORT_BASE_URL!).origin;
  const isAllowed = (url: string) => allowFailedUrls.some((pattern) => url.includes(pattern));
  page.on("pageerror", (error) => issues.push(`pageerror: ${error.message}`));
  page.on("console", (message) => {
    if (message.type() === "error" && !isAllowed(message.location()?.url ?? "")) {
      issues.push(`console.error: ${message.text()}`);
    }
  });
  page.on("requestfailed", (request) => {
    if (request.url().startsWith(origin) && !isAllowed(request.url())) {
      issues.push(`requestfailed: ${request.url()} (${request.failure()?.errorText ?? "unknown"})`);
    }
  });
  page.on("response", (response) => {
    if (response.url().startsWith(origin) && response.status() >= 400 && !isAllowed(response.url())) {
      issues.push(`http ${response.status()}: ${response.url()}`);
    }
  });
  return issues;
}

async function openPage(page: Page, url: string, allowFailedUrls: string[] = []): Promise<string[]> {
  const issues = trackPageIssues(page, allowFailedUrls);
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

test.describe("Shared header and nested navigation", () => {
  test("navigates Coverage, Tests, History, and Source tabs under a nested base path", { tag: "@flow:shared-tab-navigation" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openPage(page, EARLIER_URL);

    const tabs = page.getByRole("navigation").first();
    const mastheadStart = await boxOf(page.getByRole("banner"));

    await expect(tabs.getByRole("link", { name: "Coverage" })).toHaveAttribute("aria-current", "page");
    await expect(page.getByRole("status").filter({ hasText: "Not the latest commit." })).toBeVisible();
    await expect(page.getByRole("status").filter({ hasText: "Not the latest commit." })).toContainText(
      "Viewing an earlier commit; latest is 2222222.",
    );
    await expect(page.getByRole("link", { name: "View latest commit" })).toHaveAttribute("href", "../2222222/index.html");
    await expect(page.getByRole("link", { name: "View history" })).toHaveAttribute("href", "../index.html");

    await tabs.getByRole("link", { name: "Tests" }).click();
    await expect(page).toHaveURL(/\/_scenarios\/linked\/tests\/1111111\/tests\.html$/);
    await expect(page.getByRole("navigation").first().getByRole("link", { name: "Tests" })).toHaveAttribute("aria-current", "page");
    await expect(page.getByRole("status").filter({ hasText: "Not the latest commit." })).toContainText(
      "Viewing an earlier commit; latest is 2222222.",
    );
    expect(Math.abs((await boxOf(page.getByRole("banner"))).x - mastheadStart.x)).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX);

    await page.getByRole("navigation").first().getByRole("link", { name: "History" }).click();
    await expect(page).toHaveURL(/\/_scenarios\/linked\/tests\/index\.html$/);
    await expect(page.getByRole("navigation").first().getByRole("link", { name: "History" })).toHaveAttribute("aria-current", "page");
    await expect(page.getByRole("table").getByRole("link", { name: "1111111" })).toBeVisible();
    await expect(page.getByRole("table").getByText("Earlier baseline run")).toBeVisible();
    expect(Math.abs((await boxOf(page.getByRole("banner"))).x - mastheadStart.x)).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX);
    await expect(page.locator(".byline")).toHaveCount(0);

    await page.getByRole("table").getByRole("link", { name: "2222222" }).click();
    await expect(page).toHaveURL(/\/_scenarios\/linked\/tests\/2222222\/index\.html$/);
    await page.waitForLoadState("networkidle");
    await expect(page.getByRole("status").filter({ hasText: "Not the latest commit." })).toHaveCount(0);

    await page.getByRole("navigation").first().getByRole("link", { name: "Tests" }).click();
    await expect(page).toHaveURL(/\/_scenarios\/linked\/tests\/2222222\/tests\.html$/);
    await page.waitForLoadState("networkidle");
    await expect(page.getByRole("status").filter({ hasText: "Not the latest commit." })).toHaveCount(0);

    await page.getByRole("navigation").first().getByRole("link", { name: "Coverage" }).click();
    await expect(page).toHaveURL(/\/_scenarios\/linked\/tests\/2222222\/index\.html$/);
    await page.waitForLoadState("networkidle");

    await page.getByRole("region", { name: "Files" }).getByRole("link", { name: /Root\.swift/ }).click();
    await expect(page).toHaveURL(/\/_scenarios\/linked\/tests\/2222222\/coverage\/Root\.swift\.html$/);
    const sourceTabs = page.getByRole("navigation").first();
    await expect(sourceTabs.getByRole("link", { name: "Coverage" })).toHaveAttribute("aria-current", "page");
    await expect(sourceTabs.getByRole("link", { name: "Source" })).toHaveCount(0);

    await sourceTabs.getByRole("link", { name: "History" }).click();
    await expect(page).toHaveURL(/\/_scenarios\/linked\/tests\/index\.html$/);
    expect(issues).toEqual([]);
  });

  test("handles not-latest notice unavailable reasons, unsafe folders, and fetch failures", { tag: "@flow:shared-not-latest-failures" }, async ({ page }) => {
    await page.route("**/latest.json", (route) =>
      route.fulfill({
        contentType: "application/json",
        body: JSON.stringify({ commit: "3333333", folder: "3333333", unavailable: "Tests failed" }),
      }),
    );
    const issues = await openPage(page, EARLIER_URL);
    const notice = page.getByRole("status").filter({ hasText: "Not the latest commit." });
    await expect(notice).toContainText("Latest commit 3333333 has no coverage data (Tests failed).");
    await expect(notice.getByRole("link", { name: "View latest commit" })).toHaveAttribute("href", "../3333333/index.html");
    await expect(notice.getByRole("link", { name: "View history" })).toHaveAttribute("href", "../index.html");

    await page.unroute("**/latest.json");
    await page.route("**/latest.json", (route) =>
      route.fulfill({ contentType: "application/json", body: JSON.stringify({ folder: "../evil" }) }),
    );
    await page.reload({ waitUntil: "networkidle" });
    await expect(page.getByRole("status").filter({ hasText: "Not the latest commit." })).toHaveCount(0);
    expect(issues).toEqual([]);

    await page.unroute("**/latest.json");
    await page.route("**/latest.json", (route) => route.fulfill({ status: 404, body: "Not found" }));
    const missingIssues = trackPageIssues(page, ["latest.json"]);
    await page.reload({ waitUntil: "networkidle" });
    await expect(page.getByRole("status").filter({ hasText: "Not the latest commit." })).toHaveCount(0);
    expect(missingIssues).toEqual([]);

    await page.unroute("**/latest.json");
    await page.route("**/latest.json", (route) => route.abort("failed"));
    const networkIssues = trackPageIssues(page, ["latest.json"]);
    await page.reload({ waitUntil: "networkidle" });
    await expect(page.getByRole("status").filter({ hasText: "Not the latest commit." })).toHaveCount(0);
    expect(networkIssues).toEqual([]);
  });

  test("matches trailing-slash and URL-encoded latest folder paths", { tag: "@flow:shared-latest-folder-paths" }, async ({ page }) => {
    const earlierHTML = await (await page.request.get(EARLIER_URL)).text();
    const earlierCSS = await (await page.request.get("/_scenarios/linked/tests/1111111/report.css")).text();
    const origin = new URL(process.env.REPORT_BASE_URL!).origin;

    await page.route(`${origin}/_scenarios/linked/tests/2222222/`, (route) =>
      route.fulfill({ contentType: "text/html; charset=utf-8", body: earlierHTML }),
    );
    await page.route(`${origin}/_scenarios/linked/tests/pr%207%23a/index.html`, (route) =>
      route.fulfill({ contentType: "text/html; charset=utf-8", body: earlierHTML }),
    );
    await page.route(`${origin}/_scenarios/linked/tests/pr%207%23a/report.css`, (route) =>
      route.fulfill({ contentType: "text/css; charset=utf-8", body: earlierCSS }),
    );

    const issues = await openPage(page, "/_scenarios/linked/tests/2222222/");
    await expect(page.getByRole("status").filter({ hasText: "Not the latest commit." })).toHaveCount(0);

    await page.route("**/latest.json", (route) =>
      route.fulfill({ contentType: "application/json", body: JSON.stringify({ folder: "pr 7#a" }) }),
    );
    await page.goto("/_scenarios/linked/tests/pr%207%23a/index.html", { waitUntil: "networkidle" });
    await expect(page.getByRole("status").filter({ hasText: "Not the latest commit." })).toHaveCount(0);
    expect(issues).toEqual([]);
  });

  test("keeps long themed titles readable, preserves accessible tab names, and applies .covane.json overrides", { tag: "@flow:shared-project-settings" }, async ({ page }) => {
    await page.emulateMedia({ colorScheme: "light" });
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openPage(page, THEMED_URL);

    const tabs = page.getByRole("navigation").first();
    const coverageTab = tabs.getByRole("link", { name: "Coverage" });
    await expect(coverageTab).toHaveAttribute("aria-current", "page");
    await expect(coverageTab.locator(".tab-icon")).toBeHidden();
    await expect(tabs.getByRole("link", { name: "Tests" })).toHaveCount(0);
    await expect(tabs.getByRole("link", { name: "History" })).toHaveCount(0);

    const logo = page.getByRole("banner").locator("img");
    await expect(logo).toHaveAttribute("src", /^data:image\/svg\+xml/);
    await expect(logo).toBeVisible();
    await expect
      .poll(() =>
        logo.evaluate(
          (img: HTMLImageElement) => img.complete && img.naturalWidth > 0 && img.naturalHeight > 0,
        ),
      )
      .toBe(true);
    await expect(page.locator("link[rel='icon']")).toHaveAttribute("href", /^data:image\/svg\+xml/);
    await expect(page.getByRole("contentinfo").locator("svg")).toHaveCount(1);

    const files = page.getByRole("region", { name: "Files" });
    await expect(files).toContainText("80% and up");
    await expect(files).toContainText("60% and up");
    await expect(files).toContainText("below 60%");

    const lightBg = await page.evaluate(() => getComputedStyle(document.body).backgroundColor);
    const lightAccent = await page.evaluate(() => getComputedStyle(document.querySelector(".tabs a[aria-current]")!).color);
    await page.emulateMedia({ colorScheme: "dark" });
    const darkBg = await page.evaluate(() => getComputedStyle(document.body).backgroundColor);
    const darkAccent = await page.evaluate(() => getComputedStyle(document.querySelector(".tabs a[aria-current]")!).color);
    expect(lightBg).toBe("rgb(255, 250, 250)");
    expect(lightAccent).toBe("rgb(101, 26, 96)");
    expect(darkBg).toBe("rgb(24, 16, 24)");
    expect(darkAccent).toBe("rgb(242, 179, 235)");

    const xssFlag = await page.evaluate(() => (window as unknown as Record<string, unknown>).__covaneXSS);
    expect(xssFlag).toBeUndefined();
    await expect(page.locator(".byline script, .byline img")).toHaveCount(0);
    await expect(page.locator(".byline")).toContainText('<script>window.__covaneXSS = true;</script>');
    await expect(page.locator(".byline")).toContainText('<img src=x onerror="window.__covaneXSS = true">');

    await page.setViewportSize(PHONE_VIEWPORT);
    await expectNoPageOverflow(page);
    await expect(tabs.getByRole("link", { name: "Coverage" })).toBeVisible();
    expect(["compact", "wrapped", "icons"]).toContain(await page.getByRole("banner").getAttribute("data-fit"));

    await page.setViewportSize(NARROW_ICONS_VIEWPORT);
    await expectNoPageOverflow(page);
    await expect(coverageTab).toBeVisible();
    await expect(coverageTab.locator(".tab-icon")).toBeVisible();
    await expect(page.getByRole("banner").locator(".subtitle")).toBeHidden();
    expect(await page.getByRole("banner").evaluate((el) => el.scrollWidth <= el.clientWidth)).toBe(true);
    expect(issues).toEqual([]);
  });

  for (const scheme of ["light", "dark"] as const) {
    for (const viewport of [WIDE_VIEWPORT, PHONE_VIEWPORT]) {
      test(`renders themed header and footer cleanly in ${scheme} theme at ${viewport.width}x${viewport.height}`, { tag: "@flow:shared-themed-chrome-layout" }, async ({ page }) => {
        await page.emulateMedia({ colorScheme: scheme });
        await page.setViewportSize(viewport);
        const issues = await openPage(page, THEMED_URL);
        await expectNoPageOverflow(page);

        const headerBox = await boxOf(page.getByRole("banner"));
        const mainBox = await boxOf(page.getByRole("main"));
        const footerBox = await boxOf(page.getByRole("contentinfo"));
        expect(headerBox.y + headerBox.height).toBeLessThanOrEqual(mainBox.y + SUBPIXEL_TOLERANCE_PX);
        expect(mainBox.y + mainBox.height).toBeLessThanOrEqual(footerBox.y + SUBPIXEL_TOLERANCE_PX);
        await expect(page.getByRole("contentinfo").getByRole("link", { name: "covane" })).toHaveAttribute(
          "href",
          "https://covane.edudar.dev",
        );
        expect(issues).toEqual([]);
      });
    }
  }
});

test.describe("Shared header coarse pointer touch targets", () => {
  test.use({ hasTouch: true, isMobile: true, viewport: PHONE_VIEWPORT });

  test("gives every header tab at least 44x44 px targets and fits narrow headers", { tag: "@flow:shared-tab-touch-targets" }, async ({ page }) => {
    const issues = await openPage(page, EARLIER_URL);
    expect(await page.evaluate(() => matchMedia("(pointer: coarse)").matches)).toBe(true);

    const header = page.getByRole("banner");
    const tabs = page.getByRole("navigation").first();
    for (const viewport of [WIDE_VIEWPORT, PHONE_VIEWPORT, NARROW_ICONS_VIEWPORT]) {
      await page.setViewportSize(viewport);
      await expectNoPageOverflow(page);
      await expect
        .poll(
          () =>
            header.evaluate((el) => {
              const title = el.querySelector(".site-title")!;
              return title.scrollWidth <= title.clientWidth;
            }),
          { message: `title fits at ${viewport.width}px` },
        )
        .toBe(true);
      await expect
        .poll(() => header.evaluate((el) => el.scrollWidth <= el.clientWidth), {
          message: `header fits at ${viewport.width}px`,
        })
        .toBe(true);
      const headerBox = await boxOf(header);

      for (const name of ["Coverage", "Tests", "History"]) {
        const box = await boxOf(tabs.getByRole("link", { name }));
        expect(box.width, `${name} tab width at ${viewport.width}px`).toBeGreaterThanOrEqual(TOUCH_TARGET_PX);
        expect(box.height, `${name} tab height at ${viewport.width}px`).toBeGreaterThanOrEqual(TOUCH_TARGET_PX);
        expect(box.x, `${name} tab left edge at ${viewport.width}px`).toBeGreaterThanOrEqual(
          headerBox.x - SUBPIXEL_TOLERANCE_PX,
        );
        expect(box.x + box.width, `${name} tab right edge at ${viewport.width}px`).toBeLessThanOrEqual(
          headerBox.x + headerBox.width + SUBPIXEL_TOLERANCE_PX,
        );
      }
    }

    expect(await header.getAttribute("data-fit")).toBe("icons");
    expect(issues).toEqual([]);
  });

  test("gives Coverage, Source, and History controls at least 44 px touch targets", { tag: "@flow:shared-touch-targets" }, async ({ page }) => {
    const expectTouchTarget = async (locator: Locator, label: string) => {
      const box = await boxOf(locator);
      expect(box.width, `${label} width`).toBeGreaterThanOrEqual(TOUCH_TARGET_PX);
      expect(box.height, `${label} height`).toBeGreaterThanOrEqual(TOUCH_TARGET_PX);
    };

    // Full-bar viewport keeps every sortable Coverage column heading visible.
    await page.setViewportSize(FULL_BAR_VIEWPORT);
    const coverageIssues = await openPage(page, LATEST_URL);
    expect(await page.evaluate(() => matchMedia("(pointer: coarse)").matches)).toBe(true);

    const columnButtons = await page.locator(".columns button").all();
    expect(columnButtons.length).toBeGreaterThan(0);
    for (const button of columnButtons) {
      const name = (await button.innerText()).trim();
      await expectTouchTarget(button, `Coverage column heading "${name}"`);
    }
    await expectTouchTarget(page.locator("label.compact-toggle"), "Coverage Compact checkbox");
    expect(coverageIssues).toEqual([]);

    await page.setViewportSize(PHONE_VIEWPORT);
    const sourceIssues = await openPage(page, SOURCE_GAPS_URL);
    await expectTouchTarget(page.getByRole("link", { name: /All files/ }), "Source back link");
    const gapButtons = await page.getByRole("group", { name: "Gaps in this file" }).getByRole("button").all();
    expect(gapButtons).toHaveLength(2);
    for (const button of gapButtons) {
      const name = (await button.innerText()).trim();
      await expectTouchTarget(button, `Source gap button "${name}"`);
    }
    expect(sourceIssues).toEqual([]);

    await page.setViewportSize(WIDE_VIEWPORT);
    const historyIssues = await openPage(page, HISTORY_DENSE_URL);
    const pager = page.getByRole("navigation", { name: "History pages" });
    await expect(pager).toBeVisible();
    const pagerButtons = await pager.getByRole("button").all();
    expect(pagerButtons).toHaveLength(2);
    for (const button of pagerButtons) {
      const name = (await button.innerText()).trim();
      await expectTouchTarget(button, `History pager button "${name}"`);
    }
    const legendLabels = await page.locator(".trend-legend label").all();
    expect(legendLabels.length).toBeGreaterThan(0);
    for (const label of legendLabels) {
      const name = (await label.innerText()).trim();
      await expectTouchTarget(label, `History legend control "${name}"`);
    }
    expect(historyIssues).toEqual([]);
  });
});
