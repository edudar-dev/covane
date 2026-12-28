import assert from "node:assert/strict";
import { once } from "node:events";
import fs from "node:fs";
import net from "node:net";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import { startStaticServer } from "./site.mjs";

const HANG_TIMEOUT_MS = 10_000;

test("close drops a connection with a half-sent request", { timeout: HANG_TIMEOUT_MS }, async (t) => {
  const siteDir = fs.mkdtempSync(path.join(os.tmpdir(), "covane-rb-server-test-"));
  t.after(() => fs.rmSync(siteDir, { recursive: true, force: true }));
  const server = await startStaticServer(siteDir);
  const socket = net.connect(Number(new URL(server.url).port), "127.0.0.1");
  t.after(() => socket.destroy());
  socket.on("error", () => {});
  await once(socket, "connect");
  socket.write("GET / HTTP/1.1\r\n");
  // A served request proves the server has read from the earlier socket.
  await (await fetch(server.url)).text();

  await server.close();
});
