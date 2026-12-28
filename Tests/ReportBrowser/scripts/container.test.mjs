import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { once } from "node:events";
import fs from "node:fs";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { fileURLToPath } from "node:url";

const HANG_TIMEOUT_MS = 30_000;
const script = path.join(path.dirname(fileURLToPath(import.meta.url)), "container.mjs");

// Stands in for the docker CLI: reports each signal it is sent, then exits.
const FAKE_DOCKER = `#!/usr/bin/env node
for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => process.stdout.write("docker got " + signal + "\\n", () => process.exit(130)));
}
process.stdout.write("docker ready\\n");
setTimeout(() => process.exit(0), ${HANG_TIMEOUT_MS});
`;

/** Runs container.mjs with fake `docker` and `covane` and its own temp folder. */
function startContainerScript(t, { covane }) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), "covane-rb-container-test-"));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const tmp = path.join(root, "tmp");
  fs.mkdirSync(tmp);
  fs.writeFileSync(path.join(root, "docker"), FAKE_DOCKER, { mode: 0o755 });
  fs.writeFileSync(path.join(root, "covane"), covane, { mode: 0o755 });
  const child = spawn(process.execPath, [script], {
    stdio: ["ignore", "pipe", "inherit"],
    env: {
      ...process.env,
      PATH: `${root}${path.delimiter}${process.env.PATH}`,
      COVANE_BIN: path.join(root, "covane"),
      TMPDIR: tmp,
    },
  });
  t.after(() => child.kill("SIGKILL"));
  const run = { child, output: "", tempEntries: () => fs.readdirSync(tmp) };
  child.stdout.on("data", (chunk) => (run.output += chunk));
  return run;
}

for (const signal of ["SIGINT", "SIGTERM"]) {
  test(`${signal} while docker runs terminates it and removes the temp site`, { timeout: HANG_TIMEOUT_MS }, async (t) => {
    const run = startContainerScript(t, { covane: "#!/bin/sh\nexit 0\n" });
    while (!run.output.includes("docker ready")) await once(run.child.stdout, "data");

    run.child.kill(signal);
    const [code] = await once(run.child, "close");

    assert.match(run.output, /docker got SIGTERM/);
    assert.equal(code, 130);
    assert.deepEqual(run.tempEntries(), []);
  });
}

test("a signal during site generation skips docker and removes the temp site", { timeout: HANG_TIMEOUT_MS }, async (t) => {
  const run = startContainerScript(t, { covane: "#!/bin/sh\nkill -TERM $PPID\n" });

  const [code] = await once(run.child, "close");

  assert.equal(code, 1);
  assert.doesNotMatch(run.output, /docker/);
  assert.deepEqual(run.tempEntries(), []);
});
