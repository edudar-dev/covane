import { expect, test, type Locator, type Page } from "./web-coverage.js";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const TALL_VIEWPORT = { width: 1360, height: 1600 };
const SHORT_VIEWPORT = { width: 1360, height: 520 };
const REST_DELAY_MS = 200;
const MIN_PAGE_SIZE = 10;
const JITTER_PX = 2;
const SUBPIXEL_TOLERANCE_PX = 1;
const DENSE_RUN_COUNT = 24;
const CLOCK_START = new Date("2026-06-15T12:00:00Z");
const CLOCK_PAUSED = new Date("2026-06-15T12:00:01Z");

const DENSE_URL = "/_scenarios/history-dense/index.html";
const SINGLE_URL = "/_scenarios/history-single/index.html";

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

async function openHistory(page: Page, url: string): Promise<string[]> {
  const issues = trackPageIssues(page);
  await page.goto(url, { waitUntil: "networkidle" });
  await page.evaluate(() => document.fonts.ready);
  return issues;
}

async function runClientPoint(page: Page, runIndex: number): Promise<{ x: number; y: number }> {
  return page.evaluate((index) => {
    const plot = document.querySelector(".trend-data") as HTMLElement;
    const svg = plot.querySelector("svg") as SVGSVGElement;
    const positions = plot.dataset.positions!.split(" ").map(Number);
    const rect = svg.getBoundingClientRect();
    const x = rect.left + (positions[index] / svg.viewBox.baseVal.width) * rect.width;
    return { x, y: rect.top + rect.height / 2 };
  }, runIndex);
}

function visibleRowCount(page: Page): Promise<number> {
  return page.locator("#history-runs tbody tr:visible").count();
}

function rowFor(page: Page, commit: string): Locator {
  return page.locator("#history-runs tbody tr").filter({ has: page.getByRole("link", { name: commit, exact: true }) });
}

test.describe("History page interactions", () => {
  test("links header tabs, run rows, readout, and test cells accurately", { tag: "@flow:history-links" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);

    const nav = page.getByRole("navigation").first();
    await expect(nav.getByRole("link", { name: "History" })).toHaveAttribute("aria-current", "page");
    await expect(nav.getByRole("link", { name: "Coverage" })).toHaveAttribute("href", "h000023/index.html");
    await expect(nav.getByRole("link", { name: "Tests" })).toHaveAttribute("href", "h000024/tests.html");

    await nav.getByRole("link", { name: "Coverage" }).click();
    await expect(page).toHaveURL(/\/history-dense\/h000023\/index\.html$/);
    await expect(page.getByRole("heading", { name: "h000023/index.html" })).toBeVisible();

    await page.goto(DENSE_URL, { waitUntil: "networkidle" });
    await page.getByRole("navigation").first().getByRole("link", { name: "Tests" }).click();
    await expect(page).toHaveURL(/\/history-dense\/h000024\/tests\.html$/);

    await page.goto(DENSE_URL, { waitUntil: "networkidle" });
    const latestRow = rowFor(page, "h000023");
    await latestRow.getByRole("link", { name: /unit 120/ }).click();
    await expect(page).toHaveURL(/\/history-dense\/h000023\/tests\.html$/);

    await page.goto(DENSE_URL, { waitUntil: "networkidle" });
    const readout = page.locator(".history-readout .history-run-readout.match");
    await expect(readout).toContainText("h000024");
    await expect(readout).toContainText("No coverage data · The package tests failed");
    await readout.getByRole("link", { name: "h000024" }).click();
    await expect(page).toHaveURL(/\/history-dense\/h000024\/index\.html$/);
    expect(issues).toEqual([]);
  });

  test("decouples hover preview from engaged selection across rest, jitter, leave, and click", { tag: "@flow:history-hover-engage" }, async ({ page }) => {
    await page.clock.install({ time: CLOCK_START });
    await page.setViewportSize(SHORT_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);
    await page.clock.pauseAt(CLOCK_PAUSED);

    const slider = page.getByRole("slider", { name: "Coverage history run" });
    const readout = page.locator(".history-readout .history-run-readout.match");
    const status = page.getByRole("navigation", { name: "History pages" }).locator("span");
    const hoverLayer = page.locator(".trend-hover-layer");
    const selectedLayer = page.locator(".trend-selected-layer");

    await expect(slider).toHaveAttribute("aria-valuenow", String(DENSE_RUN_COUNT));
    await expect(status).toHaveText(`1–${MIN_PAGE_SIZE} of ${DENSE_RUN_COUNT}`);
    await expect(hoverLayer).toHaveAttribute("hidden", "");
    await expect(selectedLayer).not.toHaveAttribute("hidden");

    // Moving briefly previews the oldest run without changing selection or page.
    const oldest = await runClientPoint(page, 0);
    await page.mouse.move(oldest.x, oldest.y);
    await expect(readout).toContainText("h000001");
    await expect(slider).toHaveAttribute("aria-valuenow", "1");
    await expect(hoverLayer).not.toHaveAttribute("hidden");
    await expect(status).toHaveText(`1–${MIN_PAGE_SIZE} of ${DENSE_RUN_COUNT}`);

    // Verify active rail ticks extend downward from railTop.
    const ticks = await page.evaluate(() => {
      const plot = document.querySelector(".trend-data") as HTMLElement;
      const railTop = Number(plot.dataset.railTop);
      const sel = document.querySelector(".trend-rail-selected")!;
      const hov = document.querySelector(".trend-rail-hover")!;
      return {
        railTop,
        selY1: Number(sel.getAttribute("y1")),
        selY2: Number(sel.getAttribute("y2")),
        hovY1: Number(hov.getAttribute("y1")),
        hovY2: Number(hov.getAttribute("y2")),
      };
    });
    expect(ticks.selY1).toBe(ticks.railTop);
    expect(ticks.selY2).toBeGreaterThan(ticks.railTop);
    expect(ticks.hovY1).toBe(ticks.railTop);
    expect(ticks.hovY2).toBeGreaterThan(ticks.railTop);
    expect(ticks.selY2).toBeGreaterThan(ticks.hovY2);

    // Leaving before rest restores the previous selection and does not fire later.
    await page.mouse.move(0, 0);
    await page.clock.runFor(REST_DELAY_MS);
    await expect(readout).toContainText("h000024");
    await expect(slider).toHaveAttribute("aria-valuenow", String(DENSE_RUN_COUNT));
    await expect(hoverLayer).toHaveAttribute("hidden", "");

    // Resting with minor jitter does not postpone engagement past REST_DELAY_MS.
    await page.mouse.move(oldest.x, oldest.y);
    await page.clock.runFor(REST_DELAY_MS - 1);
    await expect(status).toHaveText(`1–${MIN_PAGE_SIZE} of ${DENSE_RUN_COUNT}`);
    await page.mouse.move(oldest.x + JITTER_PX, oldest.y + JITTER_PX);
    await page.clock.runFor(1);
    await expect(status).not.toHaveText(`1–${MIN_PAGE_SIZE} of ${DENSE_RUN_COUNT}`);
    await expect(rowFor(page, "h000001")).toBeVisible();
    await expect(readout).toContainText("h000001");

    // While engaged, moving follows immediately without another rest.
    const newest = await runClientPoint(page, DENSE_RUN_COUNT - 1);
    await page.mouse.move(newest.x, newest.y);
    await expect(status).toHaveText(`1–${MIN_PAGE_SIZE} of ${DENSE_RUN_COUNT}`);
    await expect(readout).toContainText("h000024");

    // Leaving engaged chart keeps selection; next visit requires resting or clicking again.
    await page.mouse.move(oldest.x, oldest.y);
    await expect(rowFor(page, "h000001")).toBeVisible();
    await page.mouse.move(0, 0);
    await expect(readout).toContainText("h000001");
    await page.mouse.move(newest.x, newest.y);
    await expect(rowFor(page, "h000001")).toBeVisible();

    // Click engages immediately.
    await page.mouse.click(newest.x, newest.y);
    await expect(status).toHaveText(`1–${MIN_PAGE_SIZE} of ${DENSE_RUN_COUNT}`);
    await expect(readout).toContainText("h000024");
    expect(issues).toEqual([]);
  });

  test("steps with keyboard from pointed run and cancels pending rest on external selection", { tag: "@flow:history-keyboard" }, async ({ page }) => {
    await page.clock.install({ time: CLOCK_START });
    await page.setViewportSize(SHORT_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);
    await page.clock.pauseAt(CLOCK_PAUSED);

    const slider = page.getByRole("slider", { name: "Coverage history run" });
    const readout = page.locator(".history-readout .history-run-readout.match");
    const status = page.getByRole("navigation", { name: "History pages" }).locator("span");

    const second = await runClientPoint(page, 1);
    await page.mouse.move(second.x, second.y);
    await expect(readout).toContainText("h000002");

    await slider.press("ArrowLeft");
    await expect(readout).toContainText("h000001");
    await expect(rowFor(page, "h000001")).toBeVisible();

    await slider.press("End");
    await expect(readout).toContainText("h000024");
    await expect(status).toHaveText(`1–${MIN_PAGE_SIZE} of ${DENSE_RUN_COUNT}`);

    // Moving briefly then selecting via End cancels the pending rest timer.
    const oldest = await runClientPoint(page, 0);
    await page.mouse.move(oldest.x, oldest.y);
    await slider.press("End");
    await page.clock.runFor(REST_DELAY_MS);
    await expect(readout).toContainText("h000024");
    await expect(status).toHaveText(`1–${MIN_PAGE_SIZE} of ${DENSE_RUN_COUNT}`);

    await slider.press("Home");
    await expect(readout).toContainText("h000001");
    await expect(rowFor(page, "h000001")).toBeVisible();
    expect(issues).toEqual([]);
  });

  test("paginates table, synchronizes highlight band, and protects flag selection from still pointer", { tag: "@flow:history-paging-flags" }, async ({ page }) => {
    await page.setViewportSize(SHORT_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);

    const pager = page.getByRole("navigation", { name: "History pages" });
    const newer = pager.getByRole("button", { name: "← Newer" });
    const older = pager.getByRole("button", { name: "Older →" });
    const band = page.locator(".trend-band");
    const readout = page.locator(".history-readout .history-run-readout.match");

    await expect(newer).toBeDisabled();
    await expect(older).toBeEnabled();
    await expect(band).toBeVisible();
    const firstLeft = parseFloat(await band.evaluate((el) => (el as HTMLElement).style.left));

    await older.click();
    await expect(newer).toBeEnabled();
    const secondLeft = parseFloat(await band.evaluate((el) => (el as HTMLElement).style.left));
    expect(secondLeft).toBeLessThan(firstLeft);
    expect(await visibleRowCount(page)).toBeGreaterThanOrEqual(MIN_PAGE_SIZE);

    await newer.click();
    await expect(newer).toBeDisabled();
    const returnedLeft = parseFloat(await band.evaluate((el) => (el as HTMLElement).style.left));
    expect(Math.abs(returnedLeft - firstLeft)).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX);

    // Selecting a chart flag switches page to its run and ignores synthetic hover from sliding rows.
    const flag = page.getByRole("button", { name: /Line coverage down 5\.5 points, h000008/ });
    await flag.click();
    await expect(rowFor(page, "h000008")).toBeVisible();
    await expect(readout).toContainText("h000008");

    await rowFor(page, "h000009").dispatchEvent("pointerenter", { pointerType: "mouse" });
    await expect(readout).toContainText("h000008");

    // Moving the pointer unlocks row hover selection.
    await page.mouse.move(10, 10);
    await rowFor(page, "h000009").dispatchEvent("pointerenter", { pointerType: "mouse" });
    await expect(readout).toContainText("h000009");

    // Touch tap overrides pin directly.
    await flag.click();
    await expect(readout).toContainText("h000008");
    await rowFor(page, "h000010").dispatchEvent("pointerenter", { pointerType: "touch" });
    await expect(readout).toContainText("h000010");
    expect(issues).toEqual([]);
  });

  test("toggles legend checkboxes and refits the vertical axis", { tag: "@flow:history-legend-axis" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);

    const axisLabels = () => page.locator(".trend-value").allTextContents();
    const transforms = () =>
      page.locator(".trend-scalable").evaluateAll((els) => els.map((el) => el.getAttribute("transform") ?? ""));
    await expect(page.getByText("Dashed: no data")).toBeVisible();
    await expect(page.locator(".trend-legend input[type='checkbox']")).toHaveCount(4);

    const initialAxis = await axisLabels();
    const initialTransforms = await transforms();
    expect(initialAxis).toEqual(["94.5%", "72.2%", "50.0%"]);

    const legendLabel = (name: string) => page.locator(".trend-legend label", { hasText: name });
    const legendInput = (name: string) => page.getByRole("checkbox", { name });

    await legendLabel("Conditions").click();
    await legendLabel("Branches").click();
    await legendLabel("Regions").click();
    await expect(legendInput("Regions")).not.toBeChecked();
    await expect(page.locator('.trend-lines-layer [data-series="regions"]')).toBeHidden();
    await expect(page.locator('.trend-lines-layer [data-series="lines"]')).toBeVisible();
    const linesOnlyAxis = await axisLabels();
    const linesOnlyTransforms = await transforms();
    expect(linesOnlyAxis[0]).toBe("94.5%");
    expect(linesOnlyAxis[2]).toBe("72.0%");
    expect(linesOnlyTransforms.length).toBeGreaterThan(0);
    expect(linesOnlyTransforms.every((value) => value.length > 0)).toBe(true);
    expect(linesOnlyTransforms).not.toEqual(initialTransforms);

    // Unchecking the last series keeps the previous axis labels and transforms instead of blanking them.
    await legendLabel("Lines").click();
    await expect(legendInput("Lines")).not.toBeChecked();
    await expect(page.locator('.trend-lines-layer [data-series="lines"]')).toBeHidden();
    expect(await axisLabels()).toEqual(linesOnlyAxis);
    expect(await transforms()).toEqual(linesOnlyTransforms);

    await legendLabel("Lines").click();
    await legendLabel("Regions").click();
    await legendLabel("Branches").click();
    await legendLabel("Conditions").click();
    await expect(legendInput("Conditions")).toBeChecked();
    expect(await axisLabels()).toEqual(initialAxis);
    expect(await transforms()).toEqual(initialTransforms);
    expect(issues).toEqual([]);
  });

  test("orders tied timestamps by folder and distinguishes partial, unavailable, and absent metrics", { tag: "@flow:history-row-states" }, async ({ page }) => {
    await page.setViewportSize(TALL_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);

    // Tied timestamps sort by folder ascending (h000013 before h000014).
    const order = await page.locator("#history-runs tbody tr .commit a").allTextContents();
    expect(order.indexOf("h000013")).toBeLessThan(order.indexOf("h000014"));

    // Partial coverage shows percentages with red partial labels, and the next complete run skips it.
    const partialRow = rowFor(page, "h000009");
    await expect(partialRow.locator(".lines .change")).toHaveText("partial");
    await expect(partialRow.locator(".regions .change")).toHaveText("partial");
    await expect(rowFor(page, "h000010").locator(".lines .change")).toHaveText("+2.5");

    // Absent optional metrics render dashes.
    await expect(rowFor(page, "h000011").locator(".branches")).toHaveText("—");
    await expect(rowFor(page, "h000011").locator(".conditions")).toHaveText("—");
    await expect(rowFor(page, "h000022").locator(".regions")).toHaveText("—");

    // Aggregate test counts without hasTestsPage render without a link.
    const aggTests = rowFor(page, "h000012").locator(".tests");
    await expect(aggTests).toContainText("42 (2 failed)");
    await expect(aggTests.getByRole("link")).toHaveCount(0);

    // Unavailable run without tests spans coverage and tests columns; unavailable run with tests keeps tests cell.
    await expect(rowFor(page, "h000016").locator("td.unavailable")).toHaveText("<Tests> failed & crashed");
    await expect(rowFor(page, "h000016").locator("td.unavailable")).toHaveAttribute("colspan", "5");
    await expect(rowFor(page, "h000024").locator("td.unavailable")).toHaveAttribute("colspan", "4");
    await expect(rowFor(page, "h000024").locator(".tests")).toContainText("unit 120");

    // Hostile subject stays inert and readable.
    expect(await page.evaluate(() => (window as unknown as { __covaneXSS?: unknown }).__covaneXSS)).toBeUndefined();
    await expect(rowFor(page, "h000015").locator(".subject")).toContainText("<script>window.__covaneXSS = true;</script>");
    expect(issues).toEqual([]);
  });

  test("handles single-commit history without errors", { tag: "@flow:history-single-run" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openHistory(page, SINGLE_URL);

    expect(await page.evaluate(() => (window as unknown as { __covaneTitleXSS?: unknown }).__covaneTitleXSS)).toBeUndefined();
    await expect(page.getByRole("heading", { level: 1 })).toContainText("Kit <script>window.__covaneTitleXSS = true;</script> & Co");
    await expect(page.locator(".trend-band")).toBeHidden();
    await expect(page.locator(".trend-flags")).toHaveCount(0);
    await expect(page.locator(".trend-scales")).toHaveCount(0);

    const point = await runClientPoint(page, 0);
    await page.mouse.move(point.x, point.y);
    await page.mouse.click(point.x, point.y);
    await expect(page.locator(".history-readout .history-run-readout.match")).toContainText("s000001");
    expect(issues).toEqual([]);
  });
});
