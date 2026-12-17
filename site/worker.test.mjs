// Run with: node --test site/worker.test.mjs
import assert from "node:assert/strict";
import { afterEach, test } from "node:test";
import worker from "./worker.js";

const DOWNLOADS = "https://github.com/edudar-dev/covane/releases";
const TAG = "v1.2.3";
const SCRIPT = "echo installer\n";
const realFetch = globalThis.fetch;
const realConsoleError = console.error;

afterEach(() => {
  globalThis.fetch = realFetch;
  console.error = realConsoleError;
});

// Stands in for GitHub: `replies` maps a URL to the response it gets.
function serveUpstream(replies) {
  console.error = () => {};
  globalThis.fetch = async (url) => {
    const reply = replies[url];
    if (!reply) throw new Error("unreachable: " + url);
    return reply();
  };
}

function latestRelease(filename, asset) {
  const tagged = `${DOWNLOADS}/download/${TAG}/${filename}`;
  return {
    [`${DOWNLOADS}/latest/download/${filename}`]: () =>
      new Response(null, { status: 302, headers: { location: tagged } }),
    [tagged]: asset
  };
}

const get = (path) => worker.fetch(new Request("https://covane.edudar.dev" + path));

for (const filename of ["install.sh", "install.ps1"]) {
  test(`${filename} comes from the latest release without the REST API`, async () => {
    serveUpstream(latestRelease(filename, () => new Response(SCRIPT)));
    const response = await get("/" + filename);
    assert.equal(response.status, 200);
    assert.equal(await response.text(), SCRIPT);
    assert.equal(response.headers.get("x-covane-release"), TAG);
  });
}

async function assertFetchFailure(response) {
  assert.equal(response.status, 502);
  assert.equal(response.headers.get("cache-control"), "no-store");
  assert.match(await response.text(), /Could not fetch install\.sh/);
}

async function page() {
  const response = await get("/");
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("content-type"), "text/html; charset=utf-8");
  return response.text();
}

test("the page heads with the icon, the name and the link row", async () => {
  const html = await page();
  assert.match(html, /<header>\s*<svg[^>]*>[\s\S]*?<\/svg>\s*<div>\s*<h1>covane<\/h1>/);
  for (const href of [
    "https://github.com/edudar-dev/covane",
    DOWNLOADS,
    "https://github.com/edudar-dev/covane#readme",
    "https://edudar-dev.github.io/covane/"
  ]) {
    assert.ok(html.includes(`<a href="${href}">`), href);
  }
});

test("the page follows the system theme", async () => {
  const html = await page();
  assert.match(html, /color-scheme: light dark/);
  assert.match(html, /@media \(prefers-color-scheme: dark\)/);
});

test("the page loads nothing but itself", async () => {
  const html = await page();
  assert.doesNotMatch(html, /<script|\ssrc=|@import|url\(/);
  for (const [link] of html.matchAll(/<link [^>]*>/g)) assert.match(link, /href="data:/);
});

test("an unknown path answers 404", async () => {
  assert.equal((await get("/nothing")).status, 404);
});

test("a method other than GET and HEAD answers 405", async () => {
  const request = new Request("https://covane.edudar.dev/", { method: "POST" });
  assert.equal((await worker.fetch(request)).status, 405);
});

test("an unreachable upstream answers 502", async () => {
  serveUpstream({});
  await assertFetchFailure(await get("/install.sh"));
});

test("a latest-release lookup without a redirect answers 502", async () => {
  serveUpstream({
    [`${DOWNLOADS}/latest/download/install.sh`]: () => new Response("busy", { status: 503 })
  });
  await assertFetchFailure(await get("/install.sh"));
});

test("a release without the installer answers 502", async () => {
  serveUpstream(latestRelease("install.sh", () => new Response("Not Found", { status: 404 })));
  await assertFetchFailure(await get("/install.sh"));
});
