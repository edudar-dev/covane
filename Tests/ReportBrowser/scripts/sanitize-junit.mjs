import fs from "node:fs";

function escapeRegExp(text) {
  return text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
}

function normalizePrefix(raw) {
  return raw
    .replaceAll("\\", "/")
    .replace(/^[A-Za-z]:/, "")
    .replace(/^\/+/, "")
    .replace(/\/+$/, "");
}

// Strip host or container checkout prefixes (absolute or relative via `../` chains)
// from Playwright JUnit failure output so published Tests pages contain only relative
// spec paths (D3). Root prefixes ("/" or "C:\") are skipped to avoid stripping unrelated paths.
export function sanitizeJUnitXML(xml, { browserDir, repoRoot }) {
  const candidates = [browserDir, repoRoot]
    .filter((dir) => typeof dir === "string")
    .map(normalizePrefix)
    .filter((prefix) => prefix.length > 0);
  // Longest first so `Tests/ReportBrowser` is stripped before the enclosing repo root.
  const unique = [...new Set(candidates)].sort((a, b) => b.length - a.length);
  let result = xml;
  for (const prefix of unique) {
    const pattern = new RegExp(`(?:(?:\\.\\.\\/)+|[A-Za-z]:\\/|\\/)${escapeRegExp(prefix)}\\/`, "gi");
    result = result.replace(pattern, "");
    const backslashPrefix = prefix.replaceAll("/", "\\");
    const winPattern = new RegExp(
      `(?:(?:\\.\\.\\\\)+|[A-Za-z]:\\\\|\\\\)${escapeRegExp(backslashPrefix)}\\\\`,
      "gi",
    );
    result = result.replace(winPattern, "");
  }
  return result;
}

export function sanitizeJUnitFile(junitPath, { browserDir, repoRoot }) {
  if (!fs.existsSync(junitPath)) return;
  const xml = fs.readFileSync(junitPath, "utf8");
  fs.writeFileSync(junitPath, sanitizeJUnitXML(xml, { browserDir, repoRoot }), "utf8");
}
