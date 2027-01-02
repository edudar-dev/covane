import { defineConfig, devices, type ReporterDescription } from "@playwright/test";

const baseURL = process.env.REPORT_BASE_URL;
if (!baseURL) {
  throw new Error("REPORT_BASE_URL must be set (run via `npm test`).");
}

const junitOutput =
  process.env.PLAYWRIGHT_JUNIT_OUTPUT_NAME ||
  (process.env.CI ? "test-results/junit.xml" : undefined);
const reporter: ReporterDescription[] = process.env.CI
  ? [["./scripts/scenario-annotations-reporter.mjs"], ["list"], ["html", { open: "never" }]]
  : [["./scripts/scenario-annotations-reporter.mjs"], ["list"]];
if (junitOutput) {
  reporter.push(["junit", { outputFile: junitOutput }]);
}

const includeWebKit = process.env.REPORT_WEBKIT === "1";

export default defineConfig({
  testDir: ".",
  testMatch: "**/*.spec.ts",
  testIgnore: ["**/smoke/**"],
  fullyParallel: true,
  forbidOnly: Boolean(process.env.CI),
  retries: 0,
  workers: process.env.CI ? 2 : undefined,
  timeout: 30_000,
  expect: {
    timeout: 10_000,
    toHaveScreenshot: {
      animations: "disabled",
      maxDiffPixels: 0,
    },
  },
  reporter,
  use: {
    baseURL,
    browserName: "chromium",
    locale: "en-US",
    timezoneId: "UTC",
    deviceScaleFactor: 1,
    reducedMotion: "reduce",
    trace: "retain-on-failure",
    screenshot: "only-on-failure",
  },
  projects: [
    {
      name: "chromium",
      testIgnore: ["**/smoke/**", "**/webkit-checks.spec.ts"],
      use: {
        ...devices["Desktop Chrome"],
        deviceScaleFactor: 1,
      },
    },
    ...(includeWebKit
      ? [
          {
            name: "webkit",
            testMatch: "**/webkit-checks.spec.ts",
            use: {
              ...devices["Desktop Safari"],
              deviceScaleFactor: 1,
            },
          },
        ]
      : []),
  ],
});
