import { expect, test, type Locator, type Page } from "./web-coverage.js";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const SCROLL_OFFSET_PX = 400;
const MIN_SCROLL_OFFSET_PX = 150;

const FAILED_URL = "/_scenarios/tests-failed/tests.html";
const PASSING_URL = "/_scenarios/tests-passing/tests.html";
const EMPTY_URL = "/_scenarios/tests-empty/tests.html";
const DETAILS_URL = "/_scenarios/tests-details/tests.html";
const INCOMPLETE_TESTS_URL = "/_scenarios/coverage-incomplete/tests.html";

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

function suiteRow(page: Page, text: string): Locator {
  return page.locator("details li", { hasText: text });
}

function folderWithSummary(page: Page, name: RegExp): Locator {
  return page.locator("details", { has: page.locator(":scope > summary", { hasText: name }) });
}

test.describe("Tests page interactions and states", () => {
  test("selects group tabs, swaps summaries, measures runtimes, and keeps hostile text inert", { tag: "@flow:tests-group-tabs" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openTestsPage(page, FAILED_URL);

    expect(await page.evaluate(() => (window as unknown as { __covaneXSS?: unknown }).__covaneXSS)).toBeUndefined();

    const allTab = page.getByRole("button", { name: "All", exact: true });
    const unitTab = page.getByRole("button", { name: "Unit & fast", exact: true });
    const smokeTab = page.getByRole("button", { name: "Smoke", exact: true });
    const iosTab = page.getByRole("button", { name: "IOS & API", exact: true });
    const allSummary = page.getByRole("region", { name: "All groups" });
    const unitSummary = page.getByRole("region", { name: "unit & fast" });
    const iosSummary = page.getByRole("region", { name: "iOS & API" });

    await expect(allTab).toHaveAttribute("aria-pressed", "true");
    await expect(unitTab).toHaveAttribute("aria-pressed", "false");
    await expect(allSummary).toBeVisible();
    await expect(allSummary).toContainText("14 / 17");
    await expect(allSummary).toContainText("2 failed · 1 skipped");
    await expect(allSummary).toContainText("18.50 s");
    await expect(allSummary).toContainText("1.5 s faster than baseline");
    await expect(allSummary).toContainText("+9 tests since baseline");
    await expect(allSummary).toContainText("As reported; may include waiting for the test runner.");
    await expect(unitSummary).toBeHidden();

    // Shared suite name stays isolated inside each group section.
    await expect(page.locator("summary").filter({ hasText: /^Shared\b/ })).toHaveCount(2);

    // Hostile failure message and skipped reason stay literal and readable.
    const hostileFailure = page.getByRole("article").filter({ hasText: "Alpha.Core.Parser · rejectsEmpty()" });
    await expect(hostileFailure).toContainText('<script>window.__covaneXSS = true;</script><img src=x onerror="window.__covaneXSS = true"> & "quoted"');
    await expect(suiteRow(page, "skipsOnLinux()")).toContainText("Needs <Linux> & macOS");

    await unitTab.click();
    await expect(unitTab).toHaveAttribute("aria-pressed", "true");
    await expect(allTab).toHaveAttribute("aria-pressed", "false");
    await expect(allSummary).toBeHidden();
    await expect(unitSummary).toBeVisible();
    await expect(unitSummary).toContainText("4 / 7");
    await expect(unitSummary).toContainText("3.20 s");
    await expect(unitSummary).toContainText("1.2 s slower than baseline");
    await expect(unitSummary).toContainText("+1 tests since baseline");

    await iosTab.click();
    await expect(iosSummary).toBeVisible();
    await expect(iosSummary).toContainText("new since baseline");
    await expect(iosSummary).not.toContainText("Elapsed test time");

    await smokeTab.click();
    await expect(page.getByRole("region", { name: "smoke" })).toContainText("13.00 s");
    await allTab.click();
    await expect(allSummary).toBeVisible();
    expect(issues).toEqual([]);
  });

  test("filters by Failed only, search, and distinct status messages", { tag: "@flow:tests-filters" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openTestsPage(page, FAILED_URL);

    const search = page.getByRole("searchbox", { name: "Filter tests" });
    const failedOnly = page.getByRole("checkbox", { name: "Failed only" });
    const status = page.getByRole("status").filter({ hasText: /No tests match|All tests passed/ });
    const failures = page.getByRole("heading", { name: "Failures" });
    const smokePkg = folderWithSummary(page, /^smoke_pkg\b/);
    const deepPkg = folderWithSummary(page, /^deep\b/);
    const slowSuite = folderWithSummary(page, /^slow_suite\b/);

    await expect(failedOnly).not.toBeChecked();
    await expect(status).toBeHidden();
    await expect(smokePkg).not.toHaveAttribute("open", "");
    await expect(deepPkg).not.toHaveAttribute("open", "");
    await expect(slowSuite).not.toHaveAttribute("open", "");

    // Searching by suite name opens previously collapsed ancestor folders.
    await search.fill("slow_suite");
    await expect(smokePkg).toHaveAttribute("open", "");
    await expect(deepPkg).toHaveAttribute("open", "");
    await expect(slowSuite).toHaveAttribute("open", "");
    await expect(suiteRow(page, "slowestInCollapsedSuite()")).toBeVisible();
    await expect(suiteRow(page, "scansTokens()")).toBeHidden();

    // Searching by case name keeps its matching row visible while hiding siblings.
    await search.fill("rejectsEmpty");
    await expect(suiteRow(page, "rejectsEmpty()")).toBeVisible();
    await expect(suiteRow(page, "scansTokens()")).toBeHidden();
    await expect(failures).toBeVisible();

    await search.fill("");
    await failedOnly.check();
    await expect(suiteRow(page, "rejectsEmpty()")).toBeVisible();
    await expect(suiteRow(page, "failsQuietly()")).toBeVisible();
    await expect(suiteRow(page, "parsesValid()")).toBeHidden();
    await expect(suiteRow(page, "slowestInCollapsedSuite()")).toBeHidden();

    await search.fill("no-such-case");
    await expect(status).toBeVisible();
    await expect(status).toHaveText("No tests match the filters.");
    await expect(failures).toBeHidden();

    await search.fill("");
    await page.getByRole("button", { name: "Smoke", exact: true }).click();
    await expect(status).toBeVisible();
    await expect(status).toHaveText("All tests passed.");

    await search.fill("no-such-case");
    await expect(status).toBeVisible();
    await expect(status).toHaveText("No tests match the filters.");
    expect(issues).toEqual([]);
  });

  test("follows slowest-test links into collapsed and filtered suites, focuses, and leaves failure anchors alone", { tag: "@flow:tests-slowest-links" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openTestsPage(page, FAILED_URL);

    const smokePkg = folderWithSummary(page, /^smoke_pkg\b/);
    const deepPkg = folderWithSummary(page, /^deep\b/);
    const slowSuite = folderWithSummary(page, /^slow_suite\b/);
    const slowRow = suiteRow(page, "slowestInCollapsedSuite()");
    const slowID = await slowRow.getAttribute("id");
    const failureID = await page.getByRole("article").filter({ hasText: "rejectsEmpty()" }).getAttribute("id");
    expect(slowID).toMatch(/^test-\d+$/);
    expect(failureID).toMatch(/^failure-\d+$/);

    await expect(smokePkg).not.toHaveAttribute("open", "");
    const slowestLink = page.getByRole("region", { name: "All groups" }).getByRole("link", { name: /slowestInCollapsedSuite/ });
    await slowestLink.click();

    await expect(page).toHaveURL(new RegExp(`#${slowID}$`));
    await expect(smokePkg).toHaveAttribute("open", "");
    await expect(deepPkg).toHaveAttribute("open", "");
    await expect(slowSuite).toHaveAttribute("open", "");
    await expect(slowRow).toBeFocused();

    const targetBg = await slowRow.evaluate((el) => getComputedStyle(el).backgroundColor);
    const plainBg = await suiteRow(page, "quickCheck()").evaluate((el) => getComputedStyle(el).backgroundColor);
    expect(targetBg).not.toBe(plainBg);

    // Re-clicking the same slowest link reopens manually collapsed ancestors.
    await smokePkg.locator(":scope > summary").click();
    await expect(smokePkg).not.toHaveAttribute("open", "");
    await slowestLink.click();
    await expect(smokePkg).toHaveAttribute("open", "");
    await expect(slowRow).toBeFocused();

    // Filters hiding the target clear automatically when navigated.
    const search = page.getByRole("searchbox", { name: "Filter tests" });
    const failedOnly = page.getByRole("checkbox", { name: "Failed only" });
    await search.fill("rejectsEmpty");
    await failedOnly.check();
    await expect(slowRow).toBeHidden();
    await page.evaluate((hash) => {
      location.hash = "";
      location.hash = hash;
    }, `#${slowID}`);
    await expect(search).toHaveValue("");
    await expect(failedOnly).not.toBeChecked();
    await expect(slowRow).toBeVisible();
    await expect(slowRow).toBeFocused();

    // Another selected group switches back to All when navigated.
    await page.getByRole("button", { name: "Unit & fast", exact: true }).click();
    await expect(slowRow).toBeHidden();
    await page.evaluate((hash) => {
      location.hash = "";
      location.hash = hash;
    }, `#${slowID}`);
    await expect(page.getByRole("button", { name: "All", exact: true })).toHaveAttribute("aria-pressed", "true");
    await expect(slowRow).toBeVisible();
    await expect(slowRow).toBeFocused();

    // A search that still shows the target stays intact.
    await search.fill("slowestInCollapsedSuite");
    await page.evaluate((hash) => {
      location.hash = "";
      location.hash = hash;
    }, `#${slowID}`);
    await expect(slowRow).toBeFocused();
    await expect(search).toHaveValue("slowestInCollapsedSuite");

    // Reloading a #test-<n> anchor opens ancestors and focuses the target.
    await page.goto("about:blank");
    await page.goto(`${FAILED_URL}#${slowID}`, { waitUntil: "networkidle" });
    await expect(smokePkg).toHaveAttribute("open", "");
    await expect(slowRow).toBeFocused();

    // Non-test anchors like #failure-<n> leave collapsed suites untouched and unfocused.
    await page.goto("about:blank");
    await page.goto(`${FAILED_URL}#${failureID}`, { waitUntil: "networkidle" });
    await expect(smokePkg).not.toHaveAttribute("open", "");
    await expect(page.getByRole("article").filter({ hasText: "rejectsEmpty()" })).not.toBeFocused();
    expect(issues).toEqual([]);
  });

  test("shows empty state without summary or suite list", { tag: "@flow:tests-empty-run" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openTestsPage(page, EMPTY_URL);
    await expect(page.getByRole("heading", { name: "No test results" })).toBeVisible();
    await expect(page.getByText("The run reported no test cases.")).toBeVisible();
    await expect(page.getByText("Tests passed")).toHaveCount(0);
    await expect(page.getByRole("heading", { name: "Test suites" })).toHaveCount(0);
    expect(issues).toEqual([]);
  });

  test("opens only the first nonempty path on an all-passing run without elapsed duration", { tag: "@flow:tests-passing-run" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openTestsPage(page, PASSING_URL);
    await expect(page.getByRole("heading", { name: "Failures" })).toHaveCount(0);
    await expect(page.getByRole("region", { name: "All groups" })).toContainText("All tests passed.");
    await expect(page.getByRole("region", { name: "All groups" })).not.toContainText("Elapsed test time");
    await expect(folderWithSummary(page, /^Alpha\b/)).toHaveAttribute("open", "");
    await expect(folderWithSummary(page, /^One\b/)).toHaveAttribute("open", "");
    await expect(folderWithSummary(page, /^Two\b/)).not.toHaveAttribute("open", "");
    await expect(folderWithSummary(page, /^Beta\b/)).not.toHaveAttribute("open", "");
    expect(issues).toEqual([]);
  });

  test("omits baseline deltas and incomplete banner on incomplete-coverage Tests page", { tag: "@flow:tests-incomplete-run" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    // Per docs/spec/report-ui.md, .incomplete-notice belongs on Coverage and Source pages only;
    // incomplete runs omit baseline deltas on Tests.
    const issues = await openTestsPage(page, INCOMPLETE_TESTS_URL);
    await expect(page.getByText("Tests failed: coverage may be incomplete.")).toHaveCount(0);
    await expect(page.getByText(/since baseline|faster than baseline|slower than baseline/)).toHaveCount(0);
    expect(issues).toEqual([]);
  });
});

test.describe("Tests script-disabled fallback", () => {
  test.use({ javaScriptEnabled: false });

  test("shows all group summaries, disables sticky rail, hides filters, and keeps links valid", { tag: "@flow:tests-script-disabled" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openTestsPage(page, FAILED_URL);

    const allSummary = page.getByRole("region", { name: "All groups" });
    await expect(allSummary).toBeVisible();
    await expect(page.getByRole("region", { name: "unit & fast" })).toBeVisible();
    await expect(page.getByRole("region", { name: "smoke" })).toBeVisible();
    await expect(page.getByRole("region", { name: "iOS & API" })).toBeVisible();
    await expect(page.getByRole("region", { name: "long-names" })).toBeVisible();
    await expect(page.getByRole("searchbox", { name: "Filter tests" })).toBeHidden();

    // Multiple visible summaries prevent the rail from sticking.
    const scrolled = await page.evaluate((offset) => {
      window.scrollTo(0, offset);
      return window.scrollY;
    }, SCROLL_OFFSET_PX);
    expect(scrolled).toBeGreaterThan(MIN_SCROLL_OFFSET_PX);
    expect((await boxOf(allSummary)).y).toBeLessThan(0);

    await page.evaluate(() => window.scrollTo(0, 0));
    const failureLink = page.getByRole("link", { name: "rejectsEmpty()", exact: true });
    const href = await failureLink.getAttribute("href");
    expect(href).toMatch(/^#failure-\d+$/);
    await failureLink.click();
    await expect(page).toHaveURL(new RegExp(`${href}$`));
    expect(issues).toEqual([]);
  });
});

test.describe("Tests inline case details", () => {
  test("toggles disclosures, isolates failure links, searches metadata, and lays out cleanly", { tag: "@flow:tests-case-details" }, async ({ page, browser }) => {
    const detailsRow = (name: string) => page.locator("details.suite > ul > li", { hasText: name });
    for (const scheme of ["light", "dark"] as const) {
      await page.emulateMedia({ colorScheme: scheme });
      await page.setViewportSize(WIDE_VIEWPORT);
      const issues = await openTestsPage(page, DETAILS_URL);

      const richRow = detailsRow("shows inline metadata");
      const richDetails = richRow.locator("details.case-details");
      const failingRow = detailsRow("keeps failure link independent");
      const failingDetails = failingRow.locator("details.case-details");
      const fallbackRow = detailsRow("uses fallback cue");
      const plainRow = detailsRow("plain case");

      await expect(richDetails).not.toHaveAttribute("open", "");
      await expect(plainRow.locator("details.case-details")).toHaveCount(0);
      await expect(fallbackRow.locator("details.case-details > summary")).toHaveText("Keyword");

      // Wide alignment: disclosure sits directly below the test name column (past .time).
      const timeBox = await boxOf(richRow.locator(".time"));
      const detailsBox = await boxOf(richDetails);
      expect(detailsBox.x).toBeGreaterThan(timeBox.x + timeBox.width);

      await richDetails.locator(":scope > summary").click();
      await expect(richDetails).toHaveAttribute("open", "");
      await expect(richDetails).toContainText("Rendered directly inside the case row.");
      await expect(richDetails.getByRole("link", { name: "Scenario" })).toBeVisible();

      // Expanded body children share one left edge inside the left-ruled panel and one font.
      const noteBox = await boxOf(richDetails.locator(".case-note"));
      const dlBox = await boxOf(richDetails.locator(".case-entries"));
      const linksBox = await boxOf(richDetails.locator(".case-links"));
      expect(Math.abs(dlBox.x - noteBox.x)).toBeLessThanOrEqual(1);
      expect(Math.abs(linksBox.x - noteBox.x)).toBeLessThanOrEqual(1);
      const [noteFont, linksFont] = await richDetails.evaluate((el) => [
        getComputedStyle(el.querySelector(".case-note")!).font,
        getComputedStyle(el.querySelector(".case-links")!).font,
      ]);
      expect(linksFont).toBe(noteFont);

      // Clicking the failure link jumps to the failure block without toggling details.
      await failingRow.locator(":scope > a").click();
      await expect(page).toHaveURL(/#failure-\d+$/);
      await expect(failingDetails).not.toHaveAttribute("open", "");

      // Searching matches metadata text inside collapsed details.
      const search = page.getByRole("searchbox", { name: "Filter tests" });
      await search.fill("unique-metadata-token");
      await expect(fallbackRow).toBeVisible();
      await expect(richRow).toBeHidden();
      await search.fill("");

      // Phone width: no horizontal overflow, dt stacks above dd.
      await page.setViewportSize({ width: 390, height: 844 });
      const dtBox = await boxOf(richDetails.locator("dt").first());
      const ddBox = await boxOf(richDetails.locator("dd").first());
      expect(ddBox.y).toBeGreaterThanOrEqual(dtBox.y + dtBox.height - 1);
      const overflow = await page.evaluate(() => document.documentElement.scrollWidth <= document.documentElement.clientWidth);
      expect(overflow).toBe(true);
      expect(issues).toEqual([]);
    }

    // No-JS usability: disclosures still toggle natively.
    const noJSContext = await browser.newContext({ javaScriptEnabled: false });
    const noJSPage = await noJSContext.newPage();
    try {
      await openTestsPage(noJSPage, DETAILS_URL);
      const disclosure = noJSPage.locator("details.suite > ul > li", { hasText: "shows inline metadata" }).locator("details.case-details");
      await disclosure.locator(":scope > summary").click();
      await expect(disclosure).toHaveAttribute("open", "");
    } finally {
      await noJSContext.close();
    }
  });
});
