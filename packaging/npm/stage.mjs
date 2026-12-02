import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const template = fileURLToPath(new URL("covane", import.meta.url));
const readme = fileURLToPath(new URL("../../README.md", import.meta.url));

/** Writes the package for a downloaded release (its version, binary and license) into
 * folder, ready for `npm publish`. */
export function stage(release, folder) {
  fs.cpSync(template, folder, { recursive: true });
  const manifest = path.join(folder, "package.json");
  const contents = JSON.parse(fs.readFileSync(manifest, "utf8"));
  contents.version = release.version;
  fs.writeFileSync(manifest, `${JSON.stringify(contents, null, 2)}\n`);
  fs.mkdirSync(path.join(folder, "vendor"));
  fs.copyFileSync(release.binary, path.join(folder, "vendor", "covane"));
  fs.chmodSync(path.join(folder, "vendor", "covane"), 0o755);
  fs.copyFileSync(release.license, path.join(folder, "LICENSE"));
  fs.copyFileSync(readme, path.join(folder, "README.md"));
}
