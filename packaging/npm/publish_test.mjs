import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import { afterEach, beforeEach, test } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const publisher = fileURLToPath(new URL("publish.mjs", import.meta.url));
const VERSION = "1.2.3";
const TAG = `v${VERSION}`;
const BUNDLE = `covane-${VERSION}.artifactbundle`;
const BINARY_STATUS = 64;
const BINARY = `#!/bin/sh\necho "ran with $*"\nexit ${BINARY_STATUS}\n`;

let root;
let environment;

function run(command, args, options = {}) {
  return spawnSync(command, args, { encoding: "utf8", env: environment, cwd: root, ...options });
}

// A release folder, and an npm in front of the real one that keeps what was published.
beforeEach(() => {
  root = fs.mkdtempSync(path.join(os.tmpdir(), "covane-npm-test."));
  const assets = path.join(root, "releases", "download", TAG);
  const source = path.join(root, "source");
  fs.mkdirSync(path.join(source, BUNDLE, `covane-${VERSION}-macos`, "bin"), { recursive: true });
  fs.writeFileSync(path.join(source, BUNDLE, `covane-${VERSION}-macos`, "bin", "covane"), BINARY);
  fs.writeFileSync(path.join(source, BUNDLE, "LICENSE"), "license text\n");
  fs.mkdirSync(assets, { recursive: true });
  const archive = path.join(assets, `${BUNDLE}.zip`);
  assert.equal(spawnSync("zip", ["-q", "-r", archive, BUNDLE], { cwd: source }).status, 0);
  const digest = createHash("sha256").update(fs.readFileSync(archive)).digest("hex");
  fs.writeFileSync(`${archive}.sha256`, `${digest}  ${BUNDLE}.zip\n`);

  const npm = spawnSync("which", ["npm"], { encoding: "utf8" }).stdout.trim();
  const tools = path.join(root, "tools");
  fs.mkdirSync(tools);
  fs.writeFileSync(
    path.join(tools, "npm"),
    `#!/bin/sh\necho "$1 $3 $4 $5" >> "${root}/npm.log"\n` +
      `exec "${npm}" pack "$2" --pack-destination "${root}" --silent\n`,
    { mode: 0o755 },
  );
  environment = {
    PATH: `${tools}:${process.env.PATH}`,
    HOME: path.join(root, "home"),
    TMPDIR: root,
    npm_config_cache: path.join(root, "cache"),
    npm_config_update_notifier: "false",
    COVANE_RELEASES_URL: pathToFileURL(path.join(root, "releases")).href,
    REAL_NPM: npm,
  };
});

afterEach(() => fs.rmSync(root, { recursive: true, force: true }));

function publish(...extra) {
  return run(process.execPath, [publisher, "--from-release", TAG, ...extra]);
}

const published = () => fs.readFileSync(path.join(root, "npm.log"), "utf8").trim();
const tarball = () => path.join(root, `edudar.dev-covane-${VERSION}.tgz`);

function install() {
  assert.equal(publish().status, 0);
  const prefix = path.join(root, "installed");
  const result = run(environment.REAL_NPM, ["install", "--global", "--offline", "--prefix", prefix, tarball()]);
  assert.equal(result.status, 0, result.stderr);
  return { command: path.join(prefix, "bin", "covane"),
           folder: path.join(prefix, "lib", "node_modules", "@edudar.dev", "covane") };
}

test("publishes publicly", () => {
  const result = publish();
  assert.equal(result.status, 0, result.stderr);
  assert.equal(published(), "publish --access public");
});

test("passes --dry-run to npm", () => {
  publish("--dry-run");
  assert.equal(published(), "publish --access public --dry-run");
});

test("the installed command runs the binary with its arguments and status", () => {
  const result = run(install().command, ["--title", "Kit"]);
  assert.equal(result.stdout, "ran with --title Kit\n");
  assert.equal(result.status, BINARY_STATUS);
});

test("the installed package has the release's version", () => {
  const manifest = fs.readFileSync(path.join(install().folder, "package.json"), "utf8");
  assert.equal(JSON.parse(manifest).version, VERSION);
});

test("the installed package carries the release's license", () => {
  assert.equal(fs.readFileSync(path.join(install().folder, "LICENSE"), "utf8"), "license text\n");
});

test("a missing release publishes nothing", () => {
  const result = run(process.execPath, [publisher, "--from-release", "v9.9.9"]);
  assert.match(result.stderr, /could not download/);
  assert.equal(result.status, 1);
  assert.equal(fs.existsSync(path.join(root, "npm.log")), false);
});

test("refuses to run without a release", () => {
  const result = run(process.execPath, [publisher]);
  assert.match(result.stderr, /usage:/);
  assert.equal(result.status, 64);
});

test("leaves no staging folder behind", () => {
  assert.equal(publish().status, 0);
  assert.deepEqual(fs.readdirSync(root).filter((name) => name.startsWith("covane-publish.")), []);
});
