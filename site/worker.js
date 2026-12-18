import { landingPage } from "./page.js";

// The README's screenshots, passed through so that the browser asks no other host.
const IMAGES = "https://raw.githubusercontent.com/edudar-dev/covane/main/docs/images/";
const SCREENSHOTS = [
  "coverage-light.png",
  "coverage-dark.png",
  "phone-coverage.png",
  "source.png",
  "phone-source.png",
  "tests.png",
  "history.png"
];
const RELEASES = "https://github.com/edudar-dev/covane/releases";
const CACHE = { cacheTtl: 300, cacheEverything: true };

// GitHub redirects "latest/download" to the tagged asset without using the rate-limited
// REST API. The redirect is read rather than followed because only it names the tag.
async function fetchLatestAsset(filename) {
  const latest = await fetch(RELEASES + "/latest/download/" + filename, { redirect: "manual", cf: CACHE });
  const location = latest.headers.get("location") || "";
  const tag = location.match(/\/releases\/download\/([^/]+)\//);
  if (!tag) throw new Error("no release redirect, status " + latest.status);
  const res = await fetch(location, { cf: CACHE });
  if (!res.ok) throw new Error(tag[1] + " asset status " + res.status);
  return { tag: tag[1], body: await res.text() };
}

async function proxyInstaller(filename) {
  let asset;
  try {
    asset = await fetchLatestAsset(filename);
  } catch (error) {
    console.error("installer fetch failed: " + filename, error);
    return new Response("Could not fetch " + filename + " from GitHub releases.\n", {
      status: 502,
      headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" }
    });
  }
  return new Response(asset.body, {
    status: 200,
    headers: {
      "content-type": "text/plain; charset=utf-8",
      "cache-control": "public, max-age=300",
      "x-covane-release": asset.tag
    }
  });
}

async function proxyScreenshot(name) {
  try {
    const res = await fetch(IMAGES + name, { cf: CACHE });
    if (!res.ok) throw new Error("status " + res.status);
    return new Response(res.body, {
      headers: { "content-type": "image/png", "cache-control": "public, max-age=300" }
    });
  } catch (error) {
    console.error("screenshot fetch failed: " + name, error);
    return new Response("Could not fetch " + name + " from GitHub.\n", {
      status: 502,
      headers: { "content-type": "text/plain; charset=utf-8", "cache-control": "no-store" }
    });
  }
}

const RELEASE_LOOKUP_TIMEOUT_MS = 2000;

async function latestTag() {
  try {
    const response = await fetch(RELEASES + "/latest", {
      redirect: "manual", cf: CACHE, signal: AbortSignal.timeout(RELEASE_LOOKUP_TIMEOUT_MS)
    });
    const location = response.headers.get("location") || "";
    const prefix = RELEASES + "/tag/";
    const tag = location.slice(prefix.length);
    if (response.status >= 300 && response.status < 400 && location.startsWith(prefix) &&
        /^v\d+\.\d+\.\d+(?:-[\w.-]+)?$/.test(tag)) return tag;
    console.warn("No valid latest-release redirect", response.status);
  } catch (error) {
    console.warn("Latest release unavailable", error);
  }
  return "";
}

export default {
  async fetch(request) {
    if (request.method !== "GET" && request.method !== "HEAD") {
      return new Response("Method Not Allowed", { status: 405 });
    }
    const url = new URL(request.url);
    if (url.pathname === "/" || url.pathname === "/index.html") {
      return new Response(landingPage(await latestTag()), {
        status: 200,
        headers: {
          "content-type": "text/html; charset=utf-8",
          "cache-control": "public, max-age=300"
        }
      });
    }
    if (url.pathname === "/install.sh") {
      return proxyInstaller("install.sh");
    }
    if (url.pathname === "/install.ps1") {
      return proxyInstaller("install.ps1");
    }
    const screenshot = SCREENSHOTS.find((name) => url.pathname === "/images/" + name);
    if (screenshot) {
      return proxyScreenshot(screenshot);
    }
    return new Response("Not Found", { status: 404 });
  }
};