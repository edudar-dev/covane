import { defineConfig, devices } from "@playwright/test";

const baseURL = process.env.REPORT_BASE_URL;
if (!baseURL) {
  throw new Error("REPORT_BASE_URL must be set (run via `npm run test:smoke`).");
}

export default defineConfig({
  testDir: ".",
  testMatch: "**/smoke/*.spec.ts",
  fullyParallel: true,
  forbidOnly: Boolean(process.env.CI),
  retries: 0,
  timeout: 30_000,
  expect: {
    timeout: 10_000,
  },
  reporter: [["list"]],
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
      use: {
        ...devices["Desktop Chrome"],
        deviceScaleFactor: 1,
      },
    },
  ],
});
