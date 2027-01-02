import assert from "node:assert/strict";
import test from "node:test";
import { sanitizeJUnitXML } from "./sanitize-junit.mjs";

test("strips Docker /work paths without corrupting attachments or unrelated relatives", () => {
  const xml = [
    "[[ATTACHMENT|../work/test-results/rail-layout-chromium/trace.zip]]",
    "    at /work/rail-layout.spec.ts:65:39",
    "    keep ../../../unrelated/file.txt",
  ].join("\n");
  const sanitized = sanitizeJUnitXML(xml, { browserDir: "/work", repoRoot: "/" });
  assert.equal(
    sanitized,
    [
      "[[ATTACHMENT|test-results/rail-layout-chromium/trace.zip]]",
      "    at rail-layout.spec.ts:65:39",
      "    keep ../../../unrelated/file.txt",
    ].join("\n"),
  );
});

test("strips host checkout paths at arbitrary relative depths", () => {
  const browserDir = "/Users/example/Code/covane/Tests/ReportBrowser";
  const repoRoot = "/Users/example/Code/covane";
  const xml = [
    "[[ATTACHMENT|../Users/example/Code/covane/Tests/ReportBrowser/test-results/a.png]]",
    "[[ATTACHMENT|../../Users/example/Code/covane/Tests/ReportBrowser/test-results/b.png]]",
    "[[ATTACHMENT|../../../../../Users/example/Code/covane/Tests/ReportBrowser/test-results/c.png]]",
    "    at /Users/example/Code/covane/Tests/ReportBrowser/rail-layout.spec.ts:10:5",
    "    at /Users/example/Code/covane/Sources/App.swift:1:1",
    "    keep ../../../other/path.txt",
  ].join("\n");
  const sanitized = sanitizeJUnitXML(xml, { browserDir, repoRoot });
  assert.equal(
    sanitized,
    [
      "[[ATTACHMENT|test-results/a.png]]",
      "[[ATTACHMENT|test-results/b.png]]",
      "[[ATTACHMENT|test-results/c.png]]",
      "    at rail-layout.spec.ts:10:5",
      "    at Sources/App.swift:1:1",
      "    keep ../../../other/path.txt",
    ].join("\n"),
  );
});

test("strips Windows checkout paths including single-segment folders and skips drive roots", () => {
  const xml = [
    "    at C:\\Users\\example\\Code\\covane\\Tests\\ReportBrowser\\rail-layout.spec.ts:10:5",
    "    at C:/Users/example/Code/covane/Tests/ReportBrowser/rail-layout.spec.ts:11:5",
    "[[ATTACHMENT|..\\..\\Users\\example\\Code\\covane\\Tests\\ReportBrowser\\test-results\\a.png]]",
    "    at C:\\work\\rail-layout.spec.ts:12:5",
    "    keep ..\\..\\other\\path.txt",
  ].join("\n");
  const sanitized = sanitizeJUnitXML(xml, {
    browserDir: "C:\\Users\\example\\Code\\covane\\Tests\\ReportBrowser",
    repoRoot: "C:\\",
  });
  const withSingleSegment = sanitizeJUnitXML(sanitized, {
    browserDir: "C:\\work",
    repoRoot: "C:\\",
  });
  assert.equal(
    withSingleSegment,
    [
      "    at rail-layout.spec.ts:10:5",
      "    at rail-layout.spec.ts:11:5",
      "[[ATTACHMENT|test-results\\a.png]]",
      "    at rail-layout.spec.ts:12:5",
      "    keep ..\\..\\other\\path.txt",
    ].join("\n"),
  );
});

test("preserves covane.* properties and GitHub URLs while stripping checkout paths inside values", () => {
  const xml = [
    "<properties>",
    '  <property name="covane.title" value="Shows inline details"/>',
    '  <property name="covane.link.Scenario" value="https://github.com/edudar-dev/covane/blob/abc1234/Tests/ReportBrowser/scenarios/tests.md#L10"/>',
    '  <property name="covane.note" value="Seen at /Users/example/Code/covane/Tests/ReportBrowser/tests-page.spec.ts:42"/>',
    "</properties>",
  ].join("\n");
  const sanitized = sanitizeJUnitXML(xml, {
    browserDir: "/Users/example/Code/covane/Tests/ReportBrowser",
    repoRoot: "/Users/example/Code/covane",
  });
  assert.equal(
    sanitized,
    [
      "<properties>",
      '  <property name="covane.title" value="Shows inline details"/>',
      '  <property name="covane.link.Scenario" value="https://github.com/edudar-dev/covane/blob/abc1234/Tests/ReportBrowser/scenarios/tests.md#L10"/>',
      '  <property name="covane.note" value="Seen at tests-page.spec.ts:42"/>',
      "</properties>",
    ].join("\n"),
  );
});
