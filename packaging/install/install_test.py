import functools
import hashlib
import http.server
import os
import subprocess
import tempfile
import threading
import unittest
import zipfile
from pathlib import Path

INSTALLER = Path(__file__).with_name("install.sh")
OLDER = "1.2.3"
LATEST = "1.3.0"
USAGE_STATUS = 64


class Releases(http.server.SimpleHTTPRequestHandler):
    """Serves a folder of releases and redirects /latest to a tag, as GitHub does."""

    def do_GET(self):
        if self.path == "/latest":
            self.send_response(302)
            self.send_header("Location", f"/tag/v{LATEST}")
            self.end_headers()
        else:
            super().do_GET()

    def log_message(self, *arguments):
        pass


def publish(root, version, digest=None):
    bundle = f"covane-{version}.artifactbundle"
    folder = root / "download" / f"v{version}"
    folder.mkdir(parents=True)
    archive = folder / f"{bundle}.zip"
    with zipfile.ZipFile(archive, "w") as zipped:
        zipped.writestr(f"{bundle}/covane-{version}-macos/bin/covane", f"#!/bin/sh\necho {version}\n")
    digest = digest or hashlib.sha256(archive.read_bytes()).hexdigest()
    (folder / f"{bundle}.zip.sha256").write_text(f"{digest}  {archive.name}\n")


class InstallTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.releases = self.root / "releases"
        (self.releases / "tag").mkdir(parents=True)
        (self.releases / "tag" / f"v{LATEST}").write_text("release page")
        self.target = self.root / "bin"
        handler = functools.partial(Releases, directory=str(self.releases))
        server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), handler)
        threading.Thread(target=server.serve_forever, daemon=True).start()
        self.addCleanup(server.server_close)
        self.addCleanup(server.shutdown)
        self.url = f"http://127.0.0.1:{server.server_port}"

    def install(self, *arguments, environment=None):
        env = {"PATH": os.environ["PATH"], "HOME": str(self.root / "home"),
               "TMPDIR": str(self.root), "COVANE_RELEASES_URL": self.url}
        env.update(environment or {})
        return subprocess.run(["/bin/sh", str(INSTALLER), *arguments], env=env,
                              capture_output=True, text=True)

    def installed_version(self, folder=None):
        binary = (folder or self.target) / "covane"
        return subprocess.run([str(binary)], capture_output=True, text=True).stdout.strip()

    def test_installs_the_latest_release(self):
        publish(self.releases, LATEST)
        result = self.install("--dir", str(self.target))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.installed_version(), LATEST)

    def test_installs_into_the_home_folder_by_default(self):
        publish(self.releases, LATEST)
        self.install()
        self.assertEqual(self.installed_version(self.root / "home/.local/bin"), LATEST)

    def test_installs_the_version_option(self):
        publish(self.releases, OLDER)
        self.install("--version", f"v{OLDER}", "--dir", str(self.target))
        self.assertEqual(self.installed_version(), OLDER)

    def test_installs_the_version_from_the_environment(self):
        publish(self.releases, OLDER)
        self.install("--dir", str(self.target), environment={"COVANE_VERSION": OLDER})
        self.assertEqual(self.installed_version(), OLDER)

    def test_installs_nothing_on_a_checksum_mismatch(self):
        publish(self.releases, LATEST, digest="0" * 64)
        result = self.install("--dir", str(self.target))
        self.assertIn("checksum", result.stderr)
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.target / "covane").exists())

    def test_names_a_release_it_cannot_download(self):
        result = self.install("--version", OLDER, "--dir", str(self.target))
        self.assertIn(f"v{OLDER}", result.stderr)
        self.assertEqual(result.returncode, 1)

    def test_refuses_what_is_not_a_version(self):
        result = self.install("--version", "main")
        self.assertIn("not a version", result.stderr)
        self.assertEqual(result.returncode, USAGE_STATUS)

    def test_refuses_an_unknown_option(self):
        self.assertEqual(self.install("--prefix", "x").returncode, USAGE_STATUS)

    def test_refuses_other_systems(self):
        tools = self.root / "tools"
        tools.mkdir()
        (tools / "uname").write_text("#!/bin/sh\necho Linux\n")
        (tools / "uname").chmod(0o755)
        result = self.install(environment={"PATH": f"{tools}:{os.environ['PATH']}"})
        self.assertIn("macOS only", result.stderr)
        self.assertEqual(result.returncode, 1)

    def test_leaves_no_download_behind(self):
        publish(self.releases, LATEST)
        self.assertEqual(self.install("--dir", str(self.target)).returncode, 0)
        self.assertEqual(list(self.root.glob("covane-install.*")), [])


if __name__ == "__main__":
    unittest.main()
