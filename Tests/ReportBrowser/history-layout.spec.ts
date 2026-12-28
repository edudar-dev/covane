import { expect, test, type Locator, type Page } from "./web-coverage.js";

const WIDE_VIEWPORT = { width: 1360, height: 900 };
const TALL_VIEWPORT = { width: 1360, height: 1800 };
const SHORT_VIEWPORT = { width: 1360, height: 520 };
const PHONE_VIEWPORT = { width: 390, height: 844 };
const SUBPIXEL_TOLERANCE_PX = 1;
const DATE_GAP_PX = 8;
const TOUCH_TARGET_PX = 44;
const MIN_PAGE_SIZE = 10;
const DENSE_RUN_COUNT = 24;
const CLOCK_START = new Date("2026-06-15T12:00:00Z");
const CLOCK_PAUSED = new Date("2026-06-15T12:00:01Z");
const RUN_SNAPSHOTS = process.env.REPORT_SNAPSHOTS === "1";

const DENSE_URL = "/_scenarios/history-dense/index.html";
const NO_FLAGS_URL = "/_scenarios/history-no-flags/index.html";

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

async function runClientPoint(page: Page, runIndex: number): Promise<{ x: number; y: number }> {
  return page.evaluate((index) => {
    const plot = document.querySelector(".trend-data") as HTMLElement;
    const svg = plot.querySelector("svg") as SVGSVGElement;
    const positions = plot.dataset.positions!.split(" ").map(Number);
    const rect = svg.getBoundingClientRect();
    return { x: rect.left + (positions[index] / svg.viewBox.baseVal.width) * rect.width, y: rect.top + rect.height / 2 };
  }, runIndex);
}

async function flagOverlapAndRows(page: Page) {
  return page.evaluate(() => {
    const flags = [...document.querySelectorAll(".trend-flag")] as HTMLElement[];
    const rects = flags.map((el) => el.getBoundingClientRect());
    const rows = new Set(flags.map((el) => el.style.bottom));
    let overlaps = 0;
    for (let i = 0; i < rects.length; i += 1) {
      for (let j = i + 1; j < rects.length; j += 1) {
        const a = rects[i];
        const b = rects[j];
        const horiz = a.left < b.right - 0.5 && b.left < a.right - 0.5;
        const vert = a.top < b.bottom - 0.5 && b.top < a.bottom - 0.5;
        if (horiz && vert) overlaps += 1;
      }
    }
    return { count: flags.length, rowCount: rows.size, overlaps };
  });
}

async function visibleDateRects(page: Page) {
  return page.evaluate(() => {
    const strip = document.querySelector(".trend-dates") as HTMLElement;
    const stripRect = strip.getBoundingClientRect();
    const labels = [...strip.querySelectorAll("span")].filter((el) => !el.hidden);
    return {
      ariaHidden: strip.getAttribute("aria-hidden"),
      stripLeft: stripRect.left,
      stripRight: stripRect.right,
      labels: labels.map((el) => {
        const r = el.getBoundingClientRect();
        return { text: el.textContent ?? "", left: r.left, right: r.right };
      }),
    };
  });
}

test.describe("History date labels, flags, SVG layers, and pagination sizing", () => {
  test("dates the first run of each day, clamps edges, drops collisions, and relayouts on resize", { tag: "@flow:history-date-labels" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);

    const wide = await visibleDateRects(page);
    expect(wide.ariaHidden).toBe("true");
    // Same-day runs share one label; 15 distinct UTC days span the 24 runs (Jun 15 drops at wide width).
    const uniqueTexts = new Set(wide.labels.map((l) => l.text));
    expect(uniqueTexts.size).toBe(wide.labels.length);
    for (let i = 0; i < wide.labels.length; i += 1) {
      expect(wide.labels[i].left).toBeGreaterThanOrEqual(wide.stripLeft - SUBPIXEL_TOLERANCE_PX);
      expect(wide.labels[i].right).toBeLessThanOrEqual(wide.stripRight + SUBPIXEL_TOLERANCE_PX);
      if (i > 0) {
        expect(wide.labels[i].left - wide.labels[i - 1].right).toBeGreaterThanOrEqual(DATE_GAP_PX - SUBPIXEL_TOLERANCE_PX);
      }
    }

    await page.setViewportSize(PHONE_VIEWPORT);
    await expect.poll(async () => (await visibleDateRects(page)).labels.length).toBeLessThan(wide.labels.length);
    const phone = await visibleDateRects(page);
    for (let i = 1; i < phone.labels.length; i += 1) {
      expect(phone.labels[i].left - phone.labels[i - 1].right).toBeGreaterThanOrEqual(DATE_GAP_PX - SUBPIXEL_TOLERANCE_PX);
    }

    await page.setViewportSize(WIDE_VIEWPORT);
    await expect.poll(async () => (await visibleDateRects(page)).labels.length).toBe(wide.labels.length);
    expect(issues).toEqual([]);
  });

  test("flags >=1.0 point moves, stacks collisions on resize, and stays visible when Lines is hidden", { tag: "@flow:history-flags" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);

    // +0.9 move (h000005) is omitted; exact +1.0 (h000006) and -1.0 (h000022) are included.
    await expect(page.getByRole("button", { name: /h000005/ })).toHaveCount(0);
    const upFlag = page.getByRole("button", { name: "Line coverage up 1.0 points, h000006: Exact +1.0 flag" });
    const downFlag = page.getByRole("button", { name: "Line coverage down 1.0 points, h000022: Missing regions run" });
    const noSubjectFlag = page.getByRole("button", { name: "Line coverage up 2.5 points, h000010" });
    await expect(upFlag).toHaveText("▲1.0");
    await expect(downFlag).toHaveText("▼1.0");
    await expect(noSubjectFlag).toHaveAttribute("title", "h000010");
    await expect(upFlag).toHaveAttribute("title", "Exact +1.0 flag");

    const upColor = await upFlag.evaluate((el) => getComputedStyle(el).color);
    const downColor = await downFlag.evaluate((el) => getComputedStyle(el).color);
    expect(upColor).not.toBe(downColor);

    const wideLayout = await flagOverlapAndRows(page);
    expect(wideLayout.overlaps).toBe(0);

    await page.setViewportSize(PHONE_VIEWPORT);
    await expect.poll(async () => (await flagOverlapAndRows(page)).rowCount).toBeGreaterThan(wideLayout.rowCount);
    expect((await flagOverlapAndRows(page)).overlaps).toBe(0);

    await page.setViewportSize(WIDE_VIEWPORT);
    await expect.poll(async () => (await flagOverlapAndRows(page)).rowCount).toBe(wideLayout.rowCount);

    // Hiding the Lines series leaves delta flags visible.
    await page.locator(".trend-legend label", { hasText: "Lines" }).click();
    await expect(page.locator('.trend-lines-layer [data-series="lines"]')).toBeHidden();
    await expect(upFlag).toBeVisible();

    // No-flags history omits the flag strip entirely.
    await page.goto(NO_FLAGS_URL, { waitUntil: "networkidle" });
    await expect(page.locator(".trend-flags")).toHaveCount(0);
    expect(issues).toEqual([]);
  });

  test("distinguishes islands, dashed gap bridges, hollow hover rings, and commit rail ticks", { tag: "@flow:history-gaps-ticks" }, async ({ page }) => {
    await page.clock.install({ time: CLOCK_START });
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);
    await page.clock.pauseAt(CLOCK_PAUSED);

    // Leading/trailing gaps omit bridges; interior partial/unavailable gaps draw dashed bridges.
    const counts = await page.evaluate(() => ({
      linesIslands: document.querySelectorAll(".trend-lines.trend-island").length,
      linesAnchors: document.querySelectorAll(".trend-lines.trend-anchor").length,
      linesBridges: document.querySelectorAll(".trend-lines.trend-gap").length,
      railTicks: document.querySelectorAll(".trend-rail-tick").length,
      railGaps: document.querySelectorAll(".trend-rail-tick.trend-rail-gap").length,
    }));
    expect(counts.linesIslands).toBe(1);
    expect(counts.linesAnchors).toBe(1);
    expect(counts.linesBridges).toBe(3); // h000003, h000009 (partial), h000016
    expect(counts.railTicks).toBe(DENSE_RUN_COUNT);
    expect(counts.railGaps).toBe(5); // h000001, h000003, h000009, h000016, h000024

    const markerState = () =>
      page.evaluate(() => {
        const dot = document.querySelector('.trend-hover-markers [data-series="lines"] .trend-marker');
        const core = document.querySelector('.trend-hover-markers [data-series="lines"] .trend-marker-core');
        return { isGap: dot?.classList.contains("trend-marker-gap"), coreHidden: core?.hasAttribute("hidden") };
      });

    // Hovering a measured run (h000023, index 22) shows a solid dot with hidden hollow core.
    const measuredPoint = await runClientPoint(page, 22);
    await page.mouse.move(measuredPoint.x, measuredPoint.y);
    expect(await markerState()).toEqual({ isGap: false, coreHidden: true });

    // Hovering interior partial gap (h000009, index 8) shows hollow ring marker.
    const partialPoint = await runClientPoint(page, 8);
    await page.mouse.move(partialPoint.x, partialPoint.y);
    expect(await markerState()).toEqual({ isGap: true, coreHidden: false });

    // Hovering leading gap (h000001, index 0) hides curve marker while showing guide.
    const leadingPoint = await runClientPoint(page, 0);
    await page.mouse.move(leadingPoint.x, leadingPoint.y);
    const leadingHidden = await page.evaluate(() =>
      document.querySelector('.trend-hover-markers [data-series="lines"]')?.hasAttribute("hidden"),
    );
    expect(leadingHidden).toBe(true);
    expect(issues).toEqual([]);
  });

  test("fits pagination to viewport height, preserves selection on resize, and refits on pageshow", { tag: "@flow:history-page-fit" }, async ({ page }) => {
    await page.setViewportSize(TALL_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);

    const pager = page.getByRole("navigation", { name: "History pages" });
    const band = page.locator(".trend-band");
    await expect(pager).toBeHidden();
    await expect(band).toBeHidden();
    expect(await page.locator("#history-runs tbody tr:visible").count()).toBe(DENSE_RUN_COUNT);

    await page.setViewportSize(SHORT_VIEWPORT);
    await expect(pager).toBeVisible();
    await expect(band).toBeVisible();
    await expect(pager.locator("span")).toHaveText(`1–${MIN_PAGE_SIZE} of ${DENSE_RUN_COUNT}`);

    // Select oldest run, resize taller, and verify the selected run stays on the visible page.
    await page.getByRole("slider", { name: "Coverage history run" }).press("Home");
    const oldestRow = page.locator("#history-runs tbody tr").filter({ has: page.getByRole("link", { name: "h000001" }) });
    await expect(oldestRow).toBeVisible();
    await page.setViewportSize(WIDE_VIEWPORT);
    await expect(oldestRow).toBeVisible();

    // Triggering pageshow re-measures cleanly.
    await page.evaluate(() => window.dispatchEvent(new Event("pageshow")));
    await expect(oldestRow).toBeVisible();
    expect(issues).toEqual([]);
  });

  for (const scheme of ["light", "dark"] as const) {
    for (const [label, viewport] of [["wide", WIDE_VIEWPORT], ["phone", PHONE_VIEWPORT]] as const) {
      test(`renders cleanly in ${scheme} theme at ${label} width with responsive columns`, { tag: "@flow:history-theme-layout" }, async ({ page }) => {
        await page.emulateMedia({ colorScheme: scheme });
        await page.setViewportSize(viewport);
        const issues = await openHistory(page, DENSE_URL);
        await expectNoPageOverflow(page);

        const dateHead = page.locator("#history-runs th.date");
        const branchesHead = page.locator("#history-runs th.branches");
        const linesHead = page.locator("#history-runs th.lines");
        const regionsHead = page.locator("#history-runs th.regions");
        if (label === "wide") {
          await expect(dateHead).toBeVisible();
          await expect(branchesHead).toBeVisible();
        } else {
          await expect(dateHead).toBeHidden();
          await expect(branchesHead).toBeHidden();
          await expect(page.locator("#history-runs th.tests")).toBeHidden();
          await expect(linesHead).toBeVisible();
          await expect(regionsHead).toBeVisible();
          // Phone shows unavailable reason and partial note inside the message column.
          await expect(page.locator("#history-runs tbody tr").filter({ has: page.getByRole("link", { name: "h000024" }) }).locator(".history-missing-reason")).toBeVisible();
          const partialPoint = await runClientPoint(page, 8);
          await page.mouse.click(partialPoint.x, partialPoint.y);
          await expect(page.locator("#history-runs tbody tr").filter({ has: page.getByRole("link", { name: "h000009" }) }).locator(".history-partial-note")).toBeVisible();
        }
        expect(issues).toEqual([]);
      });
    }
  }

  for (const scheme of ["light", "dark"] as const) {
    test(`matches dense history chart baseline (${scheme})`, { tag: "@flow:history-chart-pixels" }, async ({ page }) => {
      test.skip(!RUN_SNAPSHOTS, "Pixel baselines run in the pinned Linux container (npm run test:container).");
      await page.emulateMedia({ colorScheme: scheme });
      await page.setViewportSize(WIDE_VIEWPORT);
      const issues = await openHistory(page, DENSE_URL);

      await expect(page.locator(".history-chart")).toHaveScreenshot(`history-chart-wide-${scheme}.png`, {
        animations: "disabled",
      });
      expect(issues).toEqual([]);
    });
  }
});

test.describe("History timezone boundary", () => {
  test.use({ timezoneId: "America/Los_Angeles" });

  test("groups days by viewer time zone instead of UTC", { tag: "@flow:history-viewer-timezone" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);
    // 2026-06-02T00:30:00Z (h000003) is still Jun 1 in PDT; h000004 (23:30Z) starts Jun 2.
    const jun2Left = await page.evaluate(() => {
      const plot = document.querySelector(".trend-data") as HTMLElement;
      const svg = plot.querySelector("svg") as SVGSVGElement;
      const positions = plot.dataset.positions!.split(" ").map(Number);
      const scale = svg.getBoundingClientRect().width / svg.viewBox.baseVal.width;
      const label = [...document.querySelectorAll(".trend-dates span")].find((el) => el.textContent === "Jun 2") as HTMLElement;
      return { actual: parseFloat(label.style.left) + label.offsetWidth / 2, expected: positions[3] * scale };
    });
    expect(Math.abs(jun2Left.actual - jun2Left.expected)).toBeLessThanOrEqual(SUBPIXEL_TOLERANCE_PX * 2);
    const midnightRowTime = await page
      .locator("#history-runs tbody tr")
      .filter({ hasText: "h000003" })
      .locator("time")
      .textContent();
    expect(midnightRowTime).not.toContain("UTC");
    expect(midnightRowTime).toMatch(/6\/1\/26/);
    expect(issues).toEqual([]);
  });
});

test.describe("History script-disabled fallback", () => {
  test.use({ javaScriptEnabled: false });

  test("renders base SVG, CSS legend hiding, and valid links without scripts", { tag: "@flow:history-script-disabled" }, async ({ page }) => {
    await page.setViewportSize(WIDE_VIEWPORT);
    const issues = await openHistory(page, DENSE_URL);

    await expect(page.locator("svg.coverage-trend")).toBeVisible();
    await expect(page.locator("#history-runs tbody tr")).toHaveCount(DENSE_RUN_COUNT);
    await expect(page.getByRole("navigation", { name: "History pages" })).toBeHidden();

    // Pure CSS :has() legend checkbox hides the series without JS.
    await page.locator(".trend-legend label", { hasText: "Regions" }).click();
    await expect(page.locator('.trend-lines-layer [data-series="regions"]')).toBeHidden();
    await expect(page.locator('.trend-lines-layer [data-series="lines"]')).toBeVisible();

    await page.getByRole("link", { name: "h000023", exact: true }).click();
    await expect(page).toHaveURL(/\/history-dense\/h000023\/index\.html$/);
    expect(issues).toEqual([]);
  });
});

test.describe("History coarse pointer touch targets", () => {
  test.use({ hasTouch: true, isMobile: true, viewport: PHONE_VIEWPORT });

  test("gives delta flags 44px touch targets on phones", { tag: "@flow:history-flag-touch-targets" }, async ({ page }) => {
    const issues = await openHistory(page, DENSE_URL);
    const box = await boxOf(page.getByRole("button", { name: /h000006/ }));
    expect(box.height).toBeGreaterThanOrEqual(TOUCH_TARGET_PX);
    expect(box.width).toBeGreaterThanOrEqual(TOUCH_TARGET_PX);
    expect(issues).toEqual([]);
  });
});
