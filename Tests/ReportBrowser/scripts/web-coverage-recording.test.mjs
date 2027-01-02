import assert from "node:assert/strict";
import test, { after, before } from "node:test";
import { chromium } from "@playwright/test";
import { CoverageRecords, recordContexts } from "../web-coverage.ts";

const TIMEOUT_MS = 30_000;
const ORIGIN = "http://covane.test";
const FIRST_SCRIPT = 'window.first = "ran";';
const LAST_SCRIPT = 'window.last = "ran";';
const STYLE = "a { color: red; }";

const PAGES = {
  "/first": `<link rel="stylesheet" href="/style.css"><a href="/last">next</a><script>${FIRST_SCRIPT}</script>`,
  "/last": `<p>last</p><script>${LAST_SCRIPT}</script>`,
};

let browser;
before(async () => {
  browser = await chromium.launch();
});
after(() => browser.close());

/** What is recorded while `visit` uses a page of a new context. */
async function recordVisit({ javaScriptEnabled }, visit) {
  const records = new CoverageRecords();
  const restore = recordContexts(browser, records, javaScriptEnabled);
  try {
    const context = await browser.newContext({ javaScriptEnabled });
    await context.route(`${ORIGIN}/**`, (route) => {
      const { pathname } = new URL(route.request().url());
      return pathname === "/style.css"
        ? route.fulfill({ contentType: "text/css", body: STYLE })
        : route.fulfill({ contentType: "text/html", body: PAGES[pathname] });
    });
    const page = await context.newPage();
    await page.goto(`${ORIGIN}/first`);
    await visit(page);
    await context.close();
  } finally {
    restore();
  }
  return records.toJSON();
}

const ran = (records, source) =>
  records.some((record) => record.source === source && record.passes.some((ranges) => ranges.length > 0));

for (const [name, leave] of [
  ["following a link", (page) => page.click("a")],
  ["the test's own navigation", (page) => page.goto(`${ORIGIN}/last`)],
]) {
  test(`keeps the coverage of a page left by ${name}`, { timeout: TIMEOUT_MS }, async () => {
    const records = await recordVisit({ javaScriptEnabled: true }, async (page) => {
      await leave(page);
      await page.waitForURL(`${ORIGIN}/last`);
    });

    assert.deepEqual(
      [FIRST_SCRIPT, STYLE, LAST_SCRIPT].filter((source) => !ran(records, source)),
      [],
    );
  });
}

test("records the stylesheet of a page without scripts", { timeout: TIMEOUT_MS }, async () => {
  const records = await recordVisit({ javaScriptEnabled: false }, async () => {});

  assert.deepEqual(records.map(({ kind, source }) => [kind, source]), [["css", STYLE]]);
});

test("keeps the coverage of a page closed before its context", { timeout: TIMEOUT_MS }, async () => {
  const records = await recordVisit({ javaScriptEnabled: true }, async (page) => {
    await page.close();
  });

  assert.deepEqual(
    [FIRST_SCRIPT, STYLE].filter((source) => !ran(records, source)),
    [],
  );
});

test("does not warn when the context closes while a link navigation is paused", { timeout: TIMEOUT_MS }, async (t) => {
  const warnings = [];
  const originalWarn = console.warn;
  console.warn = (...args) => warnings.push(args.join(" "));
  t.after(() => {
    console.warn = originalWarn;
  });

  const records = new CoverageRecords();
  const restore = recordContexts(browser, records, true);
  try {
    const context = await browser.newContext({ javaScriptEnabled: true });
    await context.route(`${ORIGIN}/**`, (route) => {
      const { pathname } = new URL(route.request().url());
      return pathname === "/style.css"
        ? route.fulfill({ contentType: "text/css", body: STYLE })
        : route.fulfill({ contentType: "text/html", body: PAGES[pathname] });
    });

    let resolveClosed;
    const closed = new Promise((resolve) => {
      resolveClosed = resolve;
    });
    let resolveResumeAttempt;
    const resumeAttempted = new Promise((resolve) => {
      resolveResumeAttempt = resolve;
    });
    let resumeSettled;
    const newCDPSession = context.newCDPSession.bind(context);
    context.newCDPSession = async (target) => {
      const session = await newCDPSession(target);
      const send = session.send.bind(session);
      session.send = (method, params) => {
        if (method === "Debugger.resume") {
          const result = closed.then(() => send(method, params));
          resumeSettled = result.catch(() => {});
          resolveResumeAttempt();
          return result;
        }
        return send(method, params);
      };
      return session;
    };

    const page = await context.newPage();
    await page.goto(`${ORIGIN}/first`);
    const click = page.click("a").catch(() => {});
    await resumeAttempted;
    await context.close();
    resolveClosed();
    await resumeSettled;
    await click;
    // Wait for `Debugger.paused`'s `.catch(...)` handler after `resume` rejects.
    await new Promise((resolve) => setImmediate(resolve));
  } finally {
    restore();
  }

  assert.deepEqual(warnings, []);
});
