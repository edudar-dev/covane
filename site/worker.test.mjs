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
