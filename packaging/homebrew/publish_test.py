import base64
import contextlib
import hashlib
import io
import os
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest import mock

import publish

VERSION = "1.2.3"
TAG = "v" + VERSION
BUNDLE = f"covane-{VERSION}.artifactbundle"


def git(*arguments, folder):
    return subprocess.run(["git", *arguments], cwd=folder, check=True,
                          capture_output=True, text=True).stdout


class PublishTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        assets = self.root / "releases" / TAG
        assets.mkdir(parents=True)
        archive = assets / f"{BUNDLE}.zip"
        with zipfile.ZipFile(archive, "w") as zipped:
            zipped.writestr(f"{BUNDLE}/covane-{VERSION}-macos/bin/covane", "binary")
            zipped.writestr(f"{BUNDLE}/LICENSE", "license")
        self.sha256 = hashlib.sha256(archive.read_bytes()).hexdigest()
        (assets / f"{archive.name}.sha256").write_text(f"{self.sha256}  {archive.name}\n")
        self.tap = self.root / "tap.git"
        git("init", "--quiet", "--bare", str(self.tap), folder=self.root)

    def publish(self, *extra, tag=TAG):
        output = io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(output):
            status = publish.main(
                ["--from-release", tag, *extra],
                releases_url=(self.root / "releases").as_uri(),
                clone=lambda destination: git(
                    "clone", "--quiet", str(self.tap), str(destination), folder=self.root),
            )
        return status, output.getvalue()

    def published_formula(self):
        return git("show", f"HEAD:{publish.FORMULA}", folder=self.tap)

    def commit_count(self):
        return int(git("rev-list", "--count", "--all", folder=self.tap))

    def test_formula_downloads_the_release_bundle(self):
        self.publish()
        self.assertIn(f"/download/{TAG}/{BUNDLE}.zip", self.published_formula())

    def test_formula_pins_the_bundle_checksum(self):
        self.publish()
        self.assertIn(f'sha256 "{self.sha256}"', self.published_formula())

    def test_formula_leaves_no_placeholder(self):
        self.publish()
        self.assertNotRegex(self.published_formula(), "@[A-Z0-9]+@")

    def test_publishing_again_adds_no_commit(self):
        self.publish()
        status, output = self.publish()
        self.assertEqual((status, self.commit_count()), (0, 1))
        self.assertIn("Nothing changed", output)

    def test_dry_run_prints_the_formula_and_pushes_nothing(self):
        status, output = self.publish("--dry-run")
        self.assertIn(self.sha256, output)
        self.assertEqual((status, self.commit_count()), (0, 0))

    def test_a_missing_release_pushes_nothing(self):
        status, output = self.publish(tag="v9.9.9")
        self.assertIn("could not download", output)
        self.assertEqual((status, self.commit_count()), (1, 0))

    def test_reports_why_git_failed(self):
        self.tap = self.root / "missing.git"
        status, output = self.publish()
        self.assertEqual(status, 1)
        self.assertIn("missing.git", output)


class CloneTapTest(unittest.TestCase):
    def test_sends_the_token_only_through_the_environment(self):
        token = "test-token"
        with mock.patch.dict(os.environ, {"HOMEBREW_TAP_TOKEN": token}), \
                mock.patch("subprocess.run") as run:
            publish.clone_tap(Path("destination"))
        command = " ".join(run.call_args.args[0])
        header = run.call_args.kwargs["env"]["GIT_CONFIG_VALUE_0"]
        self.assertNotIn(token, command)
        self.assertIn(base64.b64encode(f"x-access-token:{token}".encode()).decode(), header)

    def test_uses_gh_without_a_token(self):
        with mock.patch.dict(os.environ, {"HOMEBREW_TAP_TOKEN": ""}), \
                mock.patch("subprocess.run") as run:
            publish.clone_tap(Path("destination"))
        self.assertEqual(run.call_args.args[0][:4], ["gh", "repo", "clone", publish.TAP])


if __name__ == "__main__":
    unittest.main()
